# Tienda en Línea – Proyecto Final (Taller de Bases de Datos)

Node.js + Express + MySQL (mysql2) con interfaz HTML/JS.

## Instalación (Windows)
1. En MySQL Workbench ejecuta, en orden, `sql/01_ddl_dml_tienda_en_linea.sql` y `sql/04_objetos_vistas_rutinas_triggers.sql`.
2. En una terminal, dentro de esta carpeta:
   ```
   npm install
   copy .env.example .env
   ```
3. Abre `.env` y escribe tu contraseña de MySQL en `DB_PASSWORD=`.
4. Inicia la aplicación:
   ```
   npm start
   ```
5. Abre http://localhost:3000

## Dónde se usa cada requisito
| Requisito | Dónde |
|---|---|
| Vistas | `vista_detalle_pedidos` (detalle de pedido), `vista_inventario` (Inventario), `vista_ventas_por_categoria` (Reporte) |
| Procedimientos | `sp_agregar_producto_pedido`, `sp_cancelar_pedido`, `sp_reporte_ventas` (llamados con `CALL` en `server.js`) |
| Funciones | `fn_nombre_completo`, `fn_total_pedido`, `fn_clasificacion_cliente` en el listado de pedidos y clientes |
| Transacciones | `enTransaccion()` en `server.js`: crear pedido completo y cancelar pedido (COMMIT / ROLLBACK) |
| Triggers | Cambiar precio o eliminar un producto en Inventario y revisar la pestaña Bitácora |
| UPDATE / DELETE condicionados | Cambiar precio y Eliminar producto (el DELETE verifica antes que exista) |
