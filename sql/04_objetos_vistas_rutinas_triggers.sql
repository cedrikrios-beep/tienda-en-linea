USE tienda_en_linea;

DROP TRIGGER IF EXISTS trg_detalle_pedido_before_insert;
DROP TRIGGER IF EXISTS trg_producto_after_update;
DROP TRIGGER IF EXISTS trg_producto_after_delete;
DROP PROCEDURE IF EXISTS sp_agregar_producto_pedido;
DROP PROCEDURE IF EXISTS sp_cancelar_pedido;
DROP PROCEDURE IF EXISTS sp_reporte_ventas;
DROP VIEW IF EXISTS vista_detalle_pedidos;
DROP VIEW IF EXISTS vista_ventas_por_categoria;
DROP VIEW IF EXISTS vista_inventario;
DROP FUNCTION IF EXISTS fn_nombre_completo;
DROP FUNCTION IF EXISTS fn_total_pedido;
DROP FUNCTION IF EXISTS fn_clasificacion_cliente;

DELIMITER $$

CREATE FUNCTION fn_nombre_completo(p_nombre VARCHAR(100), p_apellido VARCHAR(100))
RETURNS VARCHAR(201)
DETERMINISTIC
BEGIN
  RETURN CONCAT(TRIM(p_nombre), ' ', TRIM(p_apellido));
END$$

CREATE FUNCTION fn_total_pedido(p_id_pedido INT)
RETURNS DECIMAL(10,2)
READS SQL DATA
BEGIN
  DECLARE v_total DECIMAL(10,2);
  SELECT COALESCE(SUM(cantidad * precio_unitario), 0)
  INTO v_total
  FROM DETALLE_PEDIDO
  WHERE id_pedido = p_id_pedido;
  RETURN v_total;
END$$

CREATE FUNCTION fn_clasificacion_cliente(p_id_cliente INT)
RETURNS VARCHAR(10)
READS SQL DATA
BEGIN
  DECLARE v_pedidos INT;
  SELECT COUNT(*)
  INTO v_pedidos
  FROM PEDIDO
  WHERE id_cliente = p_id_cliente AND estado <> 'cancelado';
  IF v_pedidos >= 10 THEN
    RETURN 'VIP';
  ELSEIF v_pedidos >= 3 THEN
    RETURN 'Frecuente';
  END IF;
  RETURN 'Nuevo';
END$$

DELIMITER ;

CREATE VIEW vista_detalle_pedidos AS
SELECT
  PEDIDO.id_pedido,
  PEDIDO.fecha,
  PEDIDO.estado,
  CLIENTE.id_cliente,
  CONCAT(CLIENTE.nombre, ' ', CLIENTE.apellido) AS nombre_cliente,
  PRODUCTO.id_producto,
  PRODUCTO.nombre AS nombre_producto,
  DETALLE_PEDIDO.cantidad,
  DETALLE_PEDIDO.precio_unitario,
  DETALLE_PEDIDO.cantidad * DETALLE_PEDIDO.precio_unitario AS subtotal
FROM PEDIDO
INNER JOIN CLIENTE ON CLIENTE.id_cliente = PEDIDO.id_cliente
INNER JOIN DETALLE_PEDIDO ON DETALLE_PEDIDO.id_pedido = PEDIDO.id_pedido
INNER JOIN PRODUCTO ON PRODUCTO.id_producto = DETALLE_PEDIDO.id_producto;

CREATE VIEW vista_ventas_por_categoria AS
SELECT
  CATEGORIA.id_categoria,
  CATEGORIA.nombre AS categoria,
  COALESCE(SUM(CASE WHEN PEDIDO.estado <> 'cancelado' THEN DETALLE_PEDIDO.cantidad END), 0) AS unidades_vendidas,
  COALESCE(SUM(CASE WHEN PEDIDO.estado <> 'cancelado' THEN DETALLE_PEDIDO.cantidad * DETALLE_PEDIDO.precio_unitario END), 0) AS ingresos
FROM CATEGORIA
LEFT JOIN PRODUCTO ON PRODUCTO.id_categoria = CATEGORIA.id_categoria
LEFT JOIN DETALLE_PEDIDO ON DETALLE_PEDIDO.id_producto = PRODUCTO.id_producto
LEFT JOIN PEDIDO ON PEDIDO.id_pedido = DETALLE_PEDIDO.id_pedido
GROUP BY CATEGORIA.id_categoria, CATEGORIA.nombre;

CREATE VIEW vista_inventario AS
SELECT
  PRODUCTO.id_producto,
  PRODUCTO.nombre,
  CATEGORIA.nombre AS categoria,
  PRODUCTO.precio,
  PRODUCTO.stock,
  CASE
    WHEN PRODUCTO.stock = 0 THEN 'Agotado'
    WHEN PRODUCTO.stock <= 5 THEN 'Bajo'
    ELSE 'Disponible'
  END AS nivel_stock
FROM PRODUCTO
INNER JOIN CATEGORIA ON CATEGORIA.id_categoria = PRODUCTO.id_categoria;

DELIMITER $$

CREATE PROCEDURE sp_agregar_producto_pedido(
  IN p_id_pedido INT,
  IN p_id_producto INT,
  IN p_cantidad INT,
  OUT p_total_pedido DECIMAL(10,2)
)
BEGIN
  DECLARE v_estado VARCHAR(20) DEFAULT NULL;
  DECLARE v_stock INT DEFAULT NULL;
  DECLARE v_precio DECIMAL(10,2) DEFAULT NULL;

  IF p_cantidad IS NULL OR p_cantidad <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La cantidad debe ser mayor a cero';
  END IF;

  SELECT estado INTO v_estado
  FROM PEDIDO
  WHERE id_pedido = p_id_pedido
  FOR UPDATE;

  IF v_estado IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El pedido no existe';
  END IF;

  IF v_estado <> 'pendiente' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Solo se pueden modificar pedidos pendientes';
  END IF;

  SELECT stock, precio INTO v_stock, v_precio
  FROM PRODUCTO
  WHERE id_producto = p_id_producto
  FOR UPDATE;

  IF v_stock IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El producto no existe';
  END IF;

  IF v_stock < p_cantidad THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Stock insuficiente para el producto solicitado';
  END IF;

  INSERT INTO DETALLE_PEDIDO (id_pedido, id_producto, cantidad, precio_unitario)
  VALUES (p_id_pedido, p_id_producto, p_cantidad, v_precio)
  ON DUPLICATE KEY UPDATE cantidad = cantidad + p_cantidad;

  UPDATE PRODUCTO
  SET stock = stock - p_cantidad
  WHERE id_producto = p_id_producto;

  SET p_total_pedido = fn_total_pedido(p_id_pedido);

  UPDATE PEDIDO
  SET total = p_total_pedido
  WHERE id_pedido = p_id_pedido;
END$$

CREATE PROCEDURE sp_cancelar_pedido(
  IN p_id_pedido INT,
  OUT p_unidades_devueltas INT
)
BEGIN
  DECLARE v_estado VARCHAR(20) DEFAULT NULL;

  SELECT estado INTO v_estado
  FROM PEDIDO
  WHERE id_pedido = p_id_pedido
  FOR UPDATE;

  IF v_estado IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El pedido no existe';
  END IF;

  IF v_estado IN ('enviado', 'cancelado') THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Solo se pueden cancelar pedidos pendientes o pagados';
  END IF;

  SELECT COALESCE(SUM(cantidad), 0) INTO p_unidades_devueltas
  FROM DETALLE_PEDIDO
  WHERE id_pedido = p_id_pedido;

  UPDATE PRODUCTO
  INNER JOIN DETALLE_PEDIDO ON DETALLE_PEDIDO.id_producto = PRODUCTO.id_producto
  SET PRODUCTO.stock = PRODUCTO.stock + DETALLE_PEDIDO.cantidad
  WHERE DETALLE_PEDIDO.id_pedido = p_id_pedido;

  UPDATE PEDIDO
  SET estado = 'cancelado'
  WHERE id_pedido = p_id_pedido;
END$$

CREATE PROCEDURE sp_reporte_ventas(
  IN p_fecha_inicio DATE,
  IN p_fecha_fin DATE
)
BEGIN
  IF p_fecha_inicio IS NULL OR p_fecha_fin IS NULL OR p_fecha_inicio > p_fecha_fin THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El rango de fechas no es valido';
  END IF;

  SELECT
    CATEGORIA.nombre AS categoria,
    COUNT(DISTINCT PEDIDO.id_pedido) AS pedidos,
    SUM(DETALLE_PEDIDO.cantidad) AS unidades,
    SUM(DETALLE_PEDIDO.cantidad * DETALLE_PEDIDO.precio_unitario) AS ingresos
  FROM PEDIDO
  INNER JOIN DETALLE_PEDIDO ON DETALLE_PEDIDO.id_pedido = PEDIDO.id_pedido
  INNER JOIN PRODUCTO ON PRODUCTO.id_producto = DETALLE_PEDIDO.id_producto
  INNER JOIN CATEGORIA ON CATEGORIA.id_categoria = PRODUCTO.id_categoria
  WHERE PEDIDO.estado <> 'cancelado'
    AND PEDIDO.fecha >= p_fecha_inicio
    AND PEDIDO.fecha < DATE_ADD(p_fecha_fin, INTERVAL 1 DAY)
  GROUP BY CATEGORIA.id_categoria, CATEGORIA.nombre
  ORDER BY ingresos DESC;
END$$

CREATE TRIGGER trg_detalle_pedido_before_insert
BEFORE INSERT ON DETALLE_PEDIDO
FOR EACH ROW
BEGIN
  DECLARE v_stock INT DEFAULT NULL;

  SELECT stock INTO v_stock
  FROM PRODUCTO
  WHERE id_producto = NEW.id_producto;

  IF v_stock IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El producto no existe';
  END IF;

  IF v_stock < NEW.cantidad THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Stock insuficiente para el producto solicitado';
  END IF;
END$$

CREATE TRIGGER trg_producto_after_update
AFTER UPDATE ON PRODUCTO
FOR EACH ROW
BEGIN
  IF NOT (OLD.precio <=> NEW.precio) THEN
    INSERT INTO BITACORA_AUDITORIA
      (tabla_afectada, id_registro, accion, usuario_bd, valor_anterior, valor_nuevo)
    VALUES
      ('PRODUCTO', NEW.id_producto, 'UPDATE', USER(),
       CONCAT('precio=', OLD.precio), CONCAT('precio=', NEW.precio));
  END IF;
END$$

CREATE TRIGGER trg_producto_after_delete
AFTER DELETE ON PRODUCTO
FOR EACH ROW
BEGIN
  INSERT INTO BITACORA_AUDITORIA
    (tabla_afectada, id_registro, accion, usuario_bd, valor_anterior, valor_nuevo)
  VALUES
    ('PRODUCTO', OLD.id_producto, 'DELETE', USER(),
     CONCAT('nombre=', OLD.nombre, ', precio=', OLD.precio, ', stock=', OLD.stock),
     NULL);
END$$

DELIMITER ;
