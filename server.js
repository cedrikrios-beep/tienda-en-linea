require('dotenv').config();
const express = require('express');
const mysql = require('mysql2/promise');

const pool = mysql.createPool({
  host: process.env.DB_HOST || 'localhost',
  port: Number(process.env.DB_PORT || 3306),
  user: process.env.DB_USER || 'root',
  password: process.env.DB_PASSWORD || '',
  database: process.env.DB_NAME || 'tienda_en_linea',
  waitForConnections: true,
  connectionLimit: 10,
  decimalNumbers: true,
  dateStrings: true
});

const app = express();
app.use(express.json());
app.use(express.static('public'));

// ---------- utilidades ----------
const wrap = (fn) => async (req, res) => {
  try {
    await fn(req, res);
  } catch (err) {
    // 1644 = SIGNAL SQLSTATE '45000' (validaciones de procedimientos y triggers)
    const esNegocio = err.errno === 1644 || err.status === 400 || err.status === 404;
    let msg = err.sqlMessage || err.message;
    if (err.errno === 1451) msg = 'No se puede eliminar: el registro ya está relacionado con otros datos.';
    if (err.errno === 3819 || err.errno === 4025) msg = 'Un dato no cumple una restricción CHECK de la base de datos.';
    const status = err.status || (esNegocio || err.errno === 1451 || err.errno === 3819 || err.errno === 4025 ? 400 : 500);
    console.error('[ERROR]', req.method, req.url, '->', msg);
    res.status(status).json({ error: msg });
  }
};
const fallo = (status, message) => Object.assign(new Error(message), { status });
const entero = (v, nombre) => {
  const n = Number(v);
  if (!Number.isInteger(n) || n <= 0) throw fallo(400, `${nombre} no es válido`);
  return n;
};

// Ejecuta fn(conn) dentro de una transacción explícita: COMMIT si todo sale bien, ROLLBACK ante cualquier error.
async function enTransaccion(fn) {
  const conn = await pool.getConnection();
  try {
    await conn.beginTransaction();            // START TRANSACTION
    const resultado = await fn(conn);
    await conn.commit();                      // COMMIT
    return resultado;
  } catch (err) {
    await conn.rollback();                    // ROLLBACK
    throw err;
  } finally {
    conn.release();
  }
}

// Llama a sp_agregar_producto_pedido en la conexión dada y regresa el total del pedido (parámetro OUT)
async function agregarProducto(conn, idPedido, idProducto, cantidad) {
  await conn.query('CALL sp_agregar_producto_pedido(?, ?, ?, @total)', [idPedido, idProducto, cantidad]);
  const [[fila]] = await conn.query('SELECT @total AS total');
  return fila.total;
}

// ---------- catálogos ----------
app.get('/api/clientes', wrap(async (req, res) => {
  const [rows] = await pool.query(
    `SELECT id_cliente, fn_nombre_completo(nombre, apellido) AS nombre_completo,
            email, ciudad,
            (SELECT COUNT(*) FROM PEDIDO WHERE PEDIDO.id_cliente = CLIENTE.id_cliente AND PEDIDO.estado <> 'cancelado') AS pedidos,
            fn_clasificacion_cliente(id_cliente) AS clasificacion
     FROM CLIENTE ORDER BY nombre`);
  res.json(rows);
}));

app.get('/api/categorias', wrap(async (req, res) => {
  const [rows] = await pool.query('SELECT id_categoria, nombre FROM CATEGORIA ORDER BY nombre');
  res.json(rows);
}));

// ---------- pedidos ----------
// Listado paginado. Usa fn_nombre_completo, fn_total_pedido y fn_clasificacion_cliente dentro del SELECT.
app.get('/api/pedidos', wrap(async (req, res) => {
  const pagina = Math.max(1, Number(req.query.pagina) || 1);
  const tam = 8;
  const params = [];
  let where = '';
  if (req.query.estado) { where = 'WHERE PEDIDO.estado = ?'; params.push(req.query.estado); }
  const [[{ n }]] = await pool.query(`SELECT COUNT(*) AS n FROM PEDIDO ${where}`, params);
  const [rows] = await pool.query(
    `SELECT PEDIDO.id_pedido, PEDIDO.fecha, PEDIDO.estado,
            fn_nombre_completo(CLIENTE.nombre, CLIENTE.apellido) AS cliente,
            fn_clasificacion_cliente(CLIENTE.id_cliente) AS clasificacion,
            fn_total_pedido(PEDIDO.id_pedido) AS total
     FROM PEDIDO
     INNER JOIN CLIENTE ON CLIENTE.id_cliente = PEDIDO.id_cliente
     ${where}
     ORDER BY PEDIDO.fecha DESC
     LIMIT ? OFFSET ?`, [...params, tam, (pagina - 1) * tam]);
  res.json({ pagina, paginas: Math.max(1, Math.ceil(n / tam)), total_registros: n, pedidos: rows });
}));

// Detalle de un pedido: vista_detalle_pedidos
app.get('/api/pedidos/:id', wrap(async (req, res) => {
  const id = entero(req.params.id, 'El pedido');
  const [rows] = await pool.query('SELECT * FROM vista_detalle_pedidos WHERE id_pedido = ?', [id]);
  if (rows.length === 0) throw fallo(404, 'El pedido no existe o no tiene productos');
  res.json(rows);
}));

// TRANSACCIÓN 1: crear pedido completo (INSERT en PEDIDO + varias llamadas a sp_agregar_producto_pedido).
// Si falla cualquier producto (stock insuficiente, etc.) se deshace todo, incluido el pedido nuevo.
app.post('/api/pedidos', wrap(async (req, res) => {
  const idCliente = entero(req.body.id_cliente, 'El cliente');
  const items = Array.isArray(req.body.items) ? req.body.items : [];
  if (items.length === 0) throw fallo(400, 'Agrega al menos un producto al pedido');

  const resultado = await enTransaccion(async (conn) => {
    const [ins] = await conn.query('INSERT INTO PEDIDO (id_cliente) VALUES (?)', [idCliente]);
    const idPedido = ins.insertId;
    let total = 0;
    for (const it of items) {
      total = await agregarProducto(conn, idPedido, entero(it.id_producto, 'El producto'), entero(it.cantidad, 'La cantidad'));
    }
    return { id_pedido: idPedido, total };
  });
  res.status(201).json(resultado);
}));

// Agregar un producto a un pedido pendiente existente (procedimiento con parámetro OUT dentro de transacción)
app.post('/api/pedidos/:id/productos', wrap(async (req, res) => {
  const idPedido = entero(req.params.id, 'El pedido');
  const total = await enTransaccion((conn) =>
    agregarProducto(conn, idPedido, entero(req.body.id_producto, 'El producto'), entero(req.body.cantidad, 'La cantidad')));
  res.json({ id_pedido: idPedido, total });
}));

// TRANSACCIÓN 2: cancelar pedido (devuelve stock a PRODUCTO y cambia estado en PEDIDO)
app.post('/api/pedidos/:id/cancelar', wrap(async (req, res) => {
  const idPedido = entero(req.params.id, 'El pedido');
  const unidades = await enTransaccion(async (conn) => {
    await conn.query('CALL sp_cancelar_pedido(?, @unidades)', [idPedido]);
    const [[fila]] = await conn.query('SELECT @unidades AS unidades');
    return fila.unidades;
  });
  res.json({ id_pedido: idPedido, unidades_devueltas: unidades });
}));

// ---------- productos / inventario ----------
// Inventario: vista_inventario con filtros WHERE (LIKE, =) y orden
app.get('/api/productos', wrap(async (req, res) => {
  const cond = [];
  const params = [];
  if (req.query.q) { cond.push('nombre LIKE ?'); params.push(`%${req.query.q}%`); }
  if (req.query.nivel) { cond.push('nivel_stock = ?'); params.push(req.query.nivel); }
  const where = cond.length ? 'WHERE ' + cond.join(' AND ') : '';
  const [rows] = await pool.query(`SELECT * FROM vista_inventario ${where} ORDER BY id_producto`, params);
  res.json(rows);
}));

app.post('/api/productos', wrap(async (req, res) => {
  const { nombre, descripcion } = req.body;
  const precio = Number(req.body.precio);
  const stock = Number(req.body.stock);
  if (!nombre || !nombre.trim()) throw fallo(400, 'El nombre es obligatorio');
  if (!(precio > 0)) throw fallo(400, 'El precio debe ser mayor a cero');
  if (!Number.isInteger(stock) || stock < 0) throw fallo(400, 'El stock debe ser un entero mayor o igual a cero');
  const idCategoria = entero(req.body.id_categoria, 'La categoría');
  const [r] = await pool.query(
    'INSERT INTO PRODUCTO (nombre, descripcion, precio, stock, id_categoria) VALUES (?, ?, ?, ?, ?)',
    [nombre.trim(), descripcion || null, precio, stock, idCategoria]);
  res.status(201).json({ id_producto: r.insertId });
}));

// UPDATE condicionado: dispara trg_producto_after_update (bitácora) si cambia el precio
app.put('/api/productos/:id/precio', wrap(async (req, res) => {
  const id = entero(req.params.id, 'El producto');
  const precio = Number(req.body.precio);
  if (!(precio > 0)) throw fallo(400, 'El precio debe ser mayor a cero');
  const [r] = await pool.query('UPDATE PRODUCTO SET precio = ? WHERE id_producto = ?', [precio, id]);
  if (r.affectedRows === 0) throw fallo(404, 'El producto no existe');
  res.json({ ok: true });
}));

// DELETE condicionado con verificación de existencia previa; dispara trg_producto_after_delete
app.delete('/api/productos/:id', wrap(async (req, res) => {
  const id = entero(req.params.id, 'El producto');
  const [existe] = await pool.query('SELECT 1 FROM PRODUCTO WHERE id_producto = ?', [id]);
  if (existe.length === 0) throw fallo(404, 'El producto no existe');
  try {
    await pool.query('DELETE FROM PRODUCTO WHERE id_producto = ?', [id]);
  } catch (err) {
    if (err.errno === 1451) throw fallo(400, 'No se puede eliminar: el producto ya fue vendido en algún pedido.');
    throw err;
  }
  res.json({ ok: true });
}));

// ---------- reportes ----------
// Llama a sp_reporte_ventas (resultado = primer elemento del arreglo que devuelve CALL)
app.get('/api/reportes/ventas', wrap(async (req, res) => {
  const { inicio, fin } = req.query;
  if (!inicio || !fin) throw fallo(400, 'Indica fecha de inicio y de fin');
  const [resultados] = await pool.query('CALL sp_reporte_ventas(?, ?)', [inicio, fin]);
  res.json(resultados[0]);
}));

// vista_ventas_por_categoria
app.get('/api/reportes/categorias', wrap(async (req, res) => {
  const [rows] = await pool.query('SELECT * FROM vista_ventas_por_categoria ORDER BY ingresos DESC');
  res.json(rows);
}));

// ---------- bitácora ----------
app.get('/api/bitacora', wrap(async (req, res) => {
  const [rows] = await pool.query('SELECT * FROM BITACORA_AUDITORIA ORDER BY id_bitacora DESC LIMIT 100');
  res.json(rows);
}));

const PORT = Number(process.env.PORT || 3000);
pool.query('SELECT 1').then(() => {
  console.log('Conexión a MySQL correcta');
  app.listen(PORT, () => console.log(`Aplicación lista en http://localhost:${PORT}`));
}).catch((err) => {
  console.error('No se pudo conectar a MySQL:', err.message);
  console.error('Revisa tu archivo .env (usuario, contraseña y que MySQL esté encendido).');
  process.exit(1);
});
