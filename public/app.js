const $ = (s) => document.querySelector(s);
const money = (n) => Number(n).toLocaleString('es-MX', { style: 'currency', currency: 'MXN' });
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
let msgTimer;

function aviso(texto, error) {
  const el = $('#msg');
  el.textContent = texto;
  el.className = error ? 'err' : 'ok';
  clearTimeout(msgTimer);
  msgTimer = setTimeout(() => (el.className = ''), 5000);
}

async function api(url, opciones = {}) {
  const r = await fetch(url, {
    headers: { 'Content-Type': 'application/json' },
    ...opciones,
    body: opciones.body ? JSON.stringify(opciones.body) : undefined
  });
  const datos = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(datos.error || 'Error en el servidor');
  return datos;
}

// Ejecuta una acción y muestra su éxito o su error
async function intentar(fn, okTexto) {
  try {
    const r = await fn();
    if (okTexto) aviso(typeof okTexto === 'function' ? okTexto(r) : okTexto);
    return r;
  } catch (e) {
    aviso(e.message, true);
  }
}

// ---------- pestañas ----------
document.querySelectorAll('#tabs button').forEach((b) =>
  b.addEventListener('click', () => {
    document.querySelectorAll('#tabs button').forEach((x) => x.classList.toggle('active', x === b));
    document.querySelectorAll('main > section').forEach((s) => (s.hidden = s.id !== b.dataset.tab));
    cargar[b.dataset.tab]();
  }));

// ---------- pedidos ----------
let pagina = 1, pedidoAbierto = null;

async function cargarPedidos() {
  const estado = $('#f-estado').value;
  const r = await intentar(() => api(`/api/pedidos?pagina=${pagina}&estado=${encodeURIComponent(estado)}`));
  if (!r) return;
  $('#t-pedidos tbody').innerHTML = r.pedidos.map((p) => `
    <tr><td>${p.id_pedido}</td><td>${esc(p.fecha)}</td><td>${esc(p.cliente)}</td>
    <td><span class="tag ${esc(p.clasificacion)}">${esc(p.clasificacion)}</span></td>
    <td><span class="tag ${esc(p.estado)}">${esc(p.estado)}</span></td>
    <td class="num">${money(p.total)}</td>
    <td><button class="sec" data-ver="${p.id_pedido}">Ver detalle</button></td></tr>`).join('')
    || '<tr><td colspan="7">Sin pedidos</td></tr>';
  $('#p-info').textContent = `Página ${r.pagina} de ${r.paginas}`;
  $('#p-ant').disabled = r.pagina <= 1;
  $('#p-sig').disabled = r.pagina >= r.paginas;
}

async function verDetalle(id) {
  pedidoAbierto = id;
  const filas = await intentar(() => api(`/api/pedidos/${id}`));
  if (!filas) return;
  const p = filas[0];
  $('#d-titulo').textContent = `Pedido ${p.id_pedido} · ${p.nombre_cliente} · ${p.estado}`;
  $('#t-detalle tbody').innerHTML = filas.map((f) => `
    <tr><td>${esc(f.nombre_producto)}</td><td class="num">${f.cantidad}</td>
    <td class="num">${money(f.precio_unitario)}</td><td class="num">${money(f.subtotal)}</td></tr>`).join('');
  const total = filas.reduce((a, f) => a + f.subtotal, 0);
  $('#t-detalle tfoot').innerHTML = `<tr><th colspan="3" class="num">Total</th><th class="num">${money(total)}</th></tr>`;
  // Los botones siempre están activos: las reglas las valida el procedimiento almacenado y el error se muestra en pantalla.
  $('#detalle').hidden = false;
  $('#detalle').scrollIntoView({ behavior: 'smooth' });
}

$('#t-pedidos').addEventListener('click', (e) => { if (e.target.dataset.ver) verDetalle(e.target.dataset.ver); });
$('#f-estado').addEventListener('change', () => { pagina = 1; cargarPedidos(); });
$('#p-ant').addEventListener('click', () => { pagina--; cargarPedidos(); });
$('#p-sig').addEventListener('click', () => { pagina++; cargarPedidos(); });

$('#d-agregar').addEventListener('click', async () => {
  const r = await intentar(() => api(`/api/pedidos/${pedidoAbierto}/productos`, {
    method: 'POST', body: { id_producto: $('#d-producto').value, cantidad: $('#d-cantidad').value }
  }), (x) => `Producto agregado. Nuevo total: ${money(x.total)}`);
  if (r) { verDetalle(pedidoAbierto); cargarPedidos(); cargarProductosSelect(); }
});

$('#d-cancelar').addEventListener('click', async () => {
  if (!confirm(`¿Cancelar el pedido ${pedidoAbierto}? Se regresará el stock al inventario.`)) return;
  const r = await intentar(() => api(`/api/pedidos/${pedidoAbierto}/cancelar`, { method: 'POST' }),
    (x) => `Pedido cancelado. Unidades devueltas al inventario: ${x.unidades_devueltas}`);
  if (r) { verDetalle(pedidoAbierto); cargarPedidos(); cargarProductosSelect(); }
});

// ---------- nuevo pedido ----------
let productosCache = [];

async function cargarProductosSelect() {
  productosCache = (await intentar(() => api('/api/productos'))) || [];
  $('#d-producto').innerHTML = opcionesProductos();
}
const opcionesProductos = () => productosCache.map((p) =>
  `<option value="${p.id_producto}">${esc(p.nombre)} — ${money(p.precio)} (stock ${p.stock})</option>`).join('');

function agregarFila() {
  const div = document.createElement('div');
  div.className = 'item';
  div.innerHTML = `<select class="it-prod">${opcionesProductos()}</select>
    <input class="it-cant" type="number" min="1" value="1" style="width:5rem">
    <button class="sec it-quitar" type="button">Quitar</button>`;
  $('#n-items').appendChild(div);
}
$('#n-mas').addEventListener('click', agregarFila);
$('#n-items').addEventListener('click', (e) => { if (e.target.classList.contains('it-quitar')) e.target.parentElement.remove(); });

async function cargarNuevo() {
  const clientes = (await intentar(() => api('/api/clientes'))) || [];
  $('#n-cliente').innerHTML = clientes.map((c) =>
    `<option value="${c.id_cliente}">${esc(c.nombre_completo)} (${esc(c.clasificacion)})</option>`).join('');
  await cargarProductosSelect();
  $('#n-items').innerHTML = '';
  agregarFila();
}

$('#n-guardar').addEventListener('click', async () => {
  const items = [...document.querySelectorAll('#n-items .item')].map((d) => ({
    id_producto: d.querySelector('.it-prod').value, cantidad: d.querySelector('.it-cant').value
  }));
  const r = await intentar(() => api('/api/pedidos', {
    method: 'POST', body: { id_cliente: $('#n-cliente').value, items }
  }), (x) => `Pedido ${x.id_pedido} creado. Total: ${money(x.total)}`);
  if (r) cargarNuevo();
  else cargarProductosSelect(); // tras un fallo, el rollback dejó todo igual: se refresca por si acaso
});

// ---------- clientes ----------
async function cargarClientes() {
  const rows = await intentar(() => api('/api/clientes'));
  if (!rows) return;
  $('#t-clientes tbody').innerHTML = rows.map((c) => `
    <tr><td>${c.id_cliente}</td><td>${esc(c.nombre_completo)}</td><td>${esc(c.email)}</td><td>${esc(c.ciudad)}</td>
    <td class="num">${c.pedidos}</td><td><span class="tag ${esc(c.clasificacion)}">${esc(c.clasificacion)}</span></td></tr>`).join('');
}

// ---------- inventario ----------
async function cargarInventario() {
  const q = encodeURIComponent($('#i-q').value), nivel = encodeURIComponent($('#i-nivel').value);
  const rows = await intentar(() => api(`/api/productos?q=${q}&nivel=${nivel}`));
  if (!rows) return;
  $('#t-inv tbody').innerHTML = rows.map((p) => `
    <tr><td>${p.id_producto}</td><td>${esc(p.nombre)}</td><td>${esc(p.categoria)}</td>
    <td class="num">${money(p.precio)}</td><td class="num">${p.stock}</td>
    <td><span class="tag ${esc(p.nivel_stock)}">${esc(p.nivel_stock)}</span></td>
    <td><button class="sec" data-precio="${p.id_producto}" data-actual="${p.precio}">Cambiar precio</button>
        <button class="peligro" data-del="${p.id_producto}" data-nom="${esc(p.nombre)}">Eliminar</button></td></tr>`).join('')
    || '<tr><td colspan="7">Sin resultados</td></tr>';
  const cats = (await intentar(() => api('/api/categorias'))) || [];
  $('#pr-cat').innerHTML = cats.map((c) => `<option value="${c.id_categoria}">${esc(c.nombre)}</option>`).join('');
}
$('#i-q').addEventListener('input', cargarInventario);
$('#i-nivel').addEventListener('change', cargarInventario);

$('#t-inv').addEventListener('click', async (e) => {
  const b = e.target;
  if (b.dataset.precio) {
    const nuevo = prompt('Nuevo precio:', b.dataset.actual);
    if (nuevo === null) return;
    const r = await intentar(() => api(`/api/productos/${b.dataset.precio}/precio`, { method: 'PUT', body: { precio: nuevo } }),
      'Precio actualizado (queda registrado en la bitácora)');
    if (r) cargarInventario();
  } else if (b.dataset.del) {
    if (!confirm(`¿Eliminar "${b.dataset.nom}"?`)) return;
    const r = await intentar(() => api(`/api/productos/${b.dataset.del}`, { method: 'DELETE' }), 'Producto eliminado (queda registrado en la bitácora)');
    if (r) cargarInventario();
  }
});

$('#form-prod').addEventListener('submit', async (e) => {
  e.preventDefault();
  const datos = Object.fromEntries(new FormData(e.target));
  const r = await intentar(() => api('/api/productos', { method: 'POST', body: datos }), 'Producto registrado');
  if (r) { e.target.reset(); cargarInventario(); }
});

// ---------- reportes ----------
async function cargarReportes() {
  const cats = await intentar(() => api('/api/reportes/categorias'));
  if (cats) $('#t-cat tbody').innerHTML = cats.map((c) =>
    `<tr><td>${esc(c.categoria)}</td><td class="num">${c.unidades_vendidas}</td><td class="num">${money(c.ingresos)}</td></tr>`).join('');
  consultarReporte();
}
async function consultarReporte() {
  const rows = await intentar(() => api(`/api/reportes/ventas?inicio=${$('#r-ini').value}&fin=${$('#r-fin').value}`));
  if (!rows) return;
  $('#t-rep tbody').innerHTML = rows.map((r) =>
    `<tr><td>${esc(r.categoria)}</td><td class="num">${r.pedidos}</td><td class="num">${r.unidades}</td><td class="num">${money(r.ingresos)}</td></tr>`).join('')
    || '<tr><td colspan="4">Sin ventas en ese rango</td></tr>';
}
$('#r-go').addEventListener('click', consultarReporte);

// ---------- bitácora ----------
async function cargarBitacora() {
  const rows = await intentar(() => api('/api/bitacora'));
  if (!rows) return;
  $('#t-bit tbody').innerHTML = rows.map((b) => `
    <tr><td>${b.id_bitacora}</td><td>${esc(b.tabla_afectada)}</td><td>${b.id_registro}</td><td>${esc(b.accion)}</td>
    <td>${esc(b.usuario_bd)}</td><td>${esc(b.fecha_hora)}</td><td>${esc(b.valor_anterior)}</td><td>${esc(b.valor_nuevo)}</td></tr>`).join('')
    || '<tr><td colspan="8">Todavía no hay registros</td></tr>';
}

const cargar = { pedidos: async () => { await cargarProductosSelect(); cargarPedidos(); }, nuevo: cargarNuevo, clientes: cargarClientes, inventario: cargarInventario, reportes: cargarReportes, bitacora: cargarBitacora };
cargar.pedidos();
