DROP DATABASE IF EXISTS tienda_en_linea;
CREATE DATABASE tienda_en_linea CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE tienda_en_linea;

CREATE TABLE CLIENTE (
  id_cliente INT AUTO_INCREMENT PRIMARY KEY,
  nombre VARCHAR(50) NOT NULL,
  apellido VARCHAR(50) NOT NULL,
  email VARCHAR(100) NOT NULL UNIQUE,
  fecha_nacimiento DATE,
  calle VARCHAR(100),
  ciudad VARCHAR(50),
  codigo_postal VARCHAR(10),
  fecha_registro TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE CLIENTE_TELEFONO (
  id_telefono INT AUTO_INCREMENT PRIMARY KEY,
  id_cliente INT NOT NULL,
  telefono VARCHAR(20) NOT NULL,
  FOREIGN KEY (id_cliente) REFERENCES CLIENTE(id_cliente) ON DELETE CASCADE
);

CREATE TABLE CUENTA_USUARIO (
  id_cuenta INT AUTO_INCREMENT PRIMARY KEY,
  id_cliente INT NOT NULL UNIQUE,
  usuario VARCHAR(50) NOT NULL UNIQUE,
  contrasena_hash VARCHAR(255) NOT NULL,
  rol VARCHAR(10) NOT NULL DEFAULT 'lector' CHECK (rol IN ('admin', 'lector')),
  FOREIGN KEY (id_cliente) REFERENCES CLIENTE(id_cliente) ON DELETE CASCADE
);

CREATE TABLE CATEGORIA (
  id_categoria INT AUTO_INCREMENT PRIMARY KEY,
  nombre VARCHAR(50) NOT NULL UNIQUE,
  descripcion TEXT
);

CREATE TABLE PROVEEDOR (
  id_proveedor INT AUTO_INCREMENT PRIMARY KEY,
  nombre VARCHAR(100) NOT NULL,
  correo_contacto VARCHAR(100) UNIQUE,
  telefono VARCHAR(20)
);

CREATE TABLE PRODUCTO (
  id_producto INT AUTO_INCREMENT PRIMARY KEY,
  nombre VARCHAR(100) NOT NULL,
  descripcion TEXT,
  precio DECIMAL(10,2) NOT NULL CHECK (precio > 0),
  stock INT NOT NULL DEFAULT 0 CHECK (stock >= 0),
  id_categoria INT NOT NULL,
  FOREIGN KEY (id_categoria) REFERENCES CATEGORIA(id_categoria) ON DELETE RESTRICT
);

CREATE TABLE PEDIDO (
  id_pedido INT AUTO_INCREMENT PRIMARY KEY,
  fecha TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  estado VARCHAR(20) NOT NULL DEFAULT 'pendiente' CHECK (estado IN ('pendiente', 'pagado', 'enviado', 'cancelado')),
  total DECIMAL(10,2) NOT NULL DEFAULT 0 CHECK (total >= 0),
  id_cliente INT NOT NULL,
  FOREIGN KEY (id_cliente) REFERENCES CLIENTE(id_cliente) ON DELETE RESTRICT
) AUTO_INCREMENT = 1001;

CREATE TABLE DETALLE_PEDIDO (
  id_pedido INT NOT NULL,
  id_producto INT NOT NULL,
  cantidad INT NOT NULL CHECK (cantidad > 0),
  precio_unitario DECIMAL(10,2) NOT NULL CHECK (precio_unitario > 0),
  PRIMARY KEY (id_pedido, id_producto),
  FOREIGN KEY (id_pedido) REFERENCES PEDIDO(id_pedido) ON DELETE CASCADE,
  FOREIGN KEY (id_producto) REFERENCES PRODUCTO(id_producto) ON DELETE RESTRICT
);

CREATE TABLE PRODUCTO_PROVEEDOR (
  id_producto INT NOT NULL,
  id_proveedor INT NOT NULL,
  precio_compra DECIMAL(10,2) NOT NULL CHECK (precio_compra > 0),
  PRIMARY KEY (id_producto, id_proveedor),
  FOREIGN KEY (id_producto) REFERENCES PRODUCTO(id_producto) ON DELETE CASCADE,
  FOREIGN KEY (id_proveedor) REFERENCES PROVEEDOR(id_proveedor) ON DELETE RESTRICT
);

CREATE TABLE BITACORA_AUDITORIA (
  id_bitacora INT AUTO_INCREMENT PRIMARY KEY,
  tabla_afectada VARCHAR(50) NOT NULL,
  id_registro INT NOT NULL,
  accion VARCHAR(10) NOT NULL CHECK (accion IN ('INSERT', 'UPDATE', 'DELETE')),
  usuario_bd VARCHAR(100) NOT NULL,
  fecha_hora TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  valor_anterior TEXT,
  valor_nuevo TEXT
);

CREATE INDEX idx_pedido_fecha ON PEDIDO (fecha);
CREATE INDEX idx_pedido_cliente_estado ON PEDIDO (id_cliente, estado);
CREATE INDEX idx_producto_nombre ON PRODUCTO (nombre);

INSERT INTO CLIENTE (nombre, apellido, email, fecha_nacimiento, calle, ciudad, codigo_postal) VALUES
('Ana', 'López', 'ana.lopez@mail.com', '1995-03-14', 'Av. Madero 120', 'Morelia', '58000'),
('Luis', 'Pérez', 'luis.perez@mail.com', '1990-07-22', 'Calle Allende 45', 'Morelia', '58010'),
('Marta', 'Ruiz', 'marta.ruiz@mail.com', '1988-11-05', 'Blvd. García de León 300', 'Morelia', '58020'),
('Carlos', 'Hernández', 'carlos.hernandez@mail.com', '1999-01-30', 'Calle Morelos 78', 'Uruapan', '60000'),
('Sofía', 'Martínez', 'sofia.martinez@mail.com', '2001-09-12', 'Av. Lázaro Cárdenas 510', 'Morelia', '58030'),
('Diego', 'Ramírez', 'diego.ramirez@mail.com', '1993-05-18', 'Calle Hidalgo 22', 'Pátzcuaro', '61600'),
('Valeria', 'Torres', 'valeria.torres@mail.com', '1997-12-03', 'Av. Acueducto 900', 'Morelia', '58090'),
('Javier', 'Morales', 'javier.morales@mail.com', '1985-04-27', 'Calle Juárez 15', 'Zamora', '59600'),
('Paola', 'Castillo', 'paola.castillo@mail.com', '2000-08-09', 'Calle Guerrero 61', 'Morelia', '58000'),
('Ricardo', 'Vargas', 'ricardo.vargas@mail.com', '1992-02-16', 'Av. Universidad 1200', 'Morelia', '58060');

INSERT INTO CLIENTE_TELEFONO (id_cliente, telefono) VALUES
(1, '4431000001'), (1, '4431000101'), (2, '4431000002'), (3, '4431000003'),
(4, '4521000004'), (5, '4431000005'), (5, '4431000105'), (6, '4341000006'),
(7, '4431000007'), (8, '3511000008'), (9, '4431000009'), (10, '4431000010');

INSERT INTO CUENTA_USUARIO (id_cliente, usuario, contrasena_hash, rol) VALUES
(1, 'ana.lopez', 'hash_demo_01', 'admin'),
(2, 'luis.perez', 'hash_demo_02', 'lector'),
(3, 'marta.ruiz', 'hash_demo_03', 'lector'),
(4, 'carlos.hernandez', 'hash_demo_04', 'lector'),
(5, 'sofia.martinez', 'hash_demo_05', 'lector'),
(6, 'diego.ramirez', 'hash_demo_06', 'lector'),
(7, 'valeria.torres', 'hash_demo_07', 'lector'),
(8, 'javier.morales', 'hash_demo_08', 'lector'),
(9, 'paola.castillo', 'hash_demo_09', 'lector'),
(10, 'ricardo.vargas', 'hash_demo_10', 'lector');

INSERT INTO CATEGORIA (nombre, descripcion) VALUES
('Periféricos', 'Teclados, mouse y dispositivos de entrada'),
('Audio', 'Audífonos y bocinas'),
('Almacenamiento', 'Memorias USB y discos'),
('Accesorios', 'Complementos para equipo de cómputo'),
('Monitores', 'Pantallas y displays'),
('Redes', 'Routers y equipo de conectividad'),
('Impresión', 'Impresoras y consumibles'),
('Cómputo portátil', 'Laptops y tablets'),
('Gaming', 'Equipo para videojuegos'),
('Cables', 'Cables y adaptadores');

INSERT INTO PROVEEDOR (nombre, correo_contacto, telefono) VALUES
('TecnoMayoreo SA', 'ventas@tecnomayoreo.com', '5551000001'),
('Distribuidora Digital', 'contacto@distdigital.com', '5551000002'),
('Importadora Pacífico', 'pedidos@impacifico.com', '3331000003'),
('CompuSur', 'ventas@compusur.com', '5551000004'),
('ElectroNorte', 'info@electronorte.com', '8181000005'),
('Global Tech MX', 'mayoreo@globaltech.mx', '5551000006'),
('Accesorios del Bajío', 'ventas@accbajio.com', '4771000007'),
('Redes y Más', 'contacto@redesymas.com', '5551000008'),
('Pantallas Express', 'pedidos@pantallasexp.com', '3331000009'),
('Gamers Supply', 'ventas@gamerssupply.com', '5551000010');

INSERT INTO PRODUCTO (nombre, descripcion, precio, stock, id_categoria) VALUES
('Teclado mecánico', 'Teclado mecánico retroiluminado', 650.00, 10, 1),
('Mouse inalámbrico', 'Mouse óptico inalámbrico 2.4 GHz', 250.00, 3, 1),
('Audífonos', 'Audífonos con micrófono', 480.00, 15, 2),
('Memoria USB 64 GB', 'Memoria USB 3.0 de 64 GB', 120.00, 50, 3),
('Monitor 24 pulgadas', 'Monitor Full HD IPS', 2899.00, 7, 5),
('Router WiFi 6', 'Router doble banda WiFi 6', 899.00, 12, 6),
('Impresora láser', 'Impresora láser monocromática', 3200.00, 8, 7),
('Laptop 14 pulgadas', 'Laptop 8 GB RAM, 256 GB SSD', 11500.00, 4, 8),
('Control inalámbrico', 'Control para consola y PC', 780.00, 20, 9),
('Cable HDMI 2 m', 'Cable HDMI 4K de 2 metros', 90.00, 100, 10),
('Disco SSD 1 TB', 'Unidad de estado sólido de 1 TB', 1650.00, 14, 3),
('Bocina Bluetooth', 'Bocina portátil Bluetooth', 590.00, 18, 2),
('Webcam HD', 'Cámara web 1080p con micrófono', 520.00, 9, 4),
('Mousepad XL', 'Tapete extendido para escritorio', 180.00, 0, 4),
('Teclado gamer', 'Teclado gamer RGB', 1100.00, 12, 9);

INSERT INTO PRODUCTO_PROVEEDOR (id_producto, id_proveedor, precio_compra) VALUES
(1, 1, 480.00), (1, 6, 495.00), (2, 1, 170.00), (2, 7, 180.00),
(3, 2, 340.00), (4, 2, 80.00), (4, 4, 85.00), (5, 9, 2300.00),
(6, 8, 680.00), (7, 4, 2600.00), (8, 6, 9400.00), (8, 3, 9550.00),
(9, 10, 600.00), (10, 7, 45.00), (11, 3, 1300.00), (11, 5, 1320.00),
(12, 2, 430.00), (13, 5, 390.00), (14, 7, 100.00), (15, 10, 880.00);

INSERT INTO PEDIDO (fecha, estado, id_cliente) VALUES
('2026-11-02 10:15:00', 'pagado', 1),
('2026-11-03 12:30:00', 'pendiente', 2),
('2026-11-05 09:45:00', 'enviado', 1),
('2026-11-06 16:20:00', 'pagado', 3),
('2026-11-08 11:05:00', 'enviado', 4),
('2026-11-09 18:40:00', 'cancelado', 5),
('2026-11-11 13:10:00', 'pagado', 6),
('2026-11-14 15:55:00', 'pendiente', 7),
('2026-11-16 10:00:00', 'enviado', 2),
('2026-11-18 17:25:00', 'pagado', 8),
('2026-11-20 12:45:00', 'pendiente', 9),
('2026-11-22 09:30:00', 'pagado', 1);

INSERT INTO DETALLE_PEDIDO (id_pedido, id_producto, cantidad, precio_unitario) VALUES
(1001, 1, 1, 650.00), (1001, 2, 2, 250.00),
(1002, 3, 1, 480.00),
(1003, 2, 1, 250.00), (1003, 4, 3, 120.00),
(1004, 5, 1, 2899.00), (1004, 10, 2, 90.00),
(1005, 8, 1, 11500.00), (1005, 13, 1, 520.00),
(1006, 6, 1, 899.00),
(1007, 11, 2, 1650.00), (1007, 4, 2, 120.00),
(1008, 9, 1, 780.00), (1008, 15, 1, 1100.00),
(1009, 12, 1, 590.00), (1009, 14, 3, 180.00),
(1010, 7, 1, 3200.00),
(1011, 1, 1, 650.00), (1011, 13, 2, 520.00),
(1012, 12, 2, 590.00), (1012, 10, 4, 90.00);

UPDATE PEDIDO
SET total = (
  SELECT COALESCE(SUM(DETALLE_PEDIDO.cantidad * DETALLE_PEDIDO.precio_unitario), 0)
  FROM DETALLE_PEDIDO
  WHERE DETALLE_PEDIDO.id_pedido = PEDIDO.id_pedido
)
WHERE id_pedido >= 1001;
