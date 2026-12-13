-- VISTAS DE KAMILA (V05, V06, V07)


-- V05: vw_usuarios_rol_carrera
-- Descripcion: lista todos los usuarios con su rol y su carrera.
-- Aplicacion: consulta general de usuarios para el administrador.
-- Se usa LEFT JOIN con carrera porque hay usuarios sin carrera, como el administrador.
CREATE OR REPLACE VIEW vw_usuarios_rol_carrera AS
SELECT u.id_usuario, u.nombres, u.correo, r.nombre AS rol, c.nombre AS carrera
FROM usuario u
INNER JOIN rol r ON r.id_rol = u.id_rol
LEFT JOIN carrera c ON c.id_carrera = u.id_carrera;

-- Prueba V05
SELECT * FROM vw_usuarios_rol_carrera ORDER BY id_usuario;


-- V06: vw_carreras_facultad
-- Descripcion: muestra cada facultad con el total de sus carreras.
-- Aplicacion: reporte de la estructura academica.
CREATE OR REPLACE VIEW vw_carreras_facultad AS
SELECT f.id_facultad, f.nombre AS facultad, COUNT(c.id_carrera) AS total_carreras
FROM facultad f
LEFT JOIN carrera c ON c.id_facultad = f.id_facultad
GROUP BY f.id_facultad, f.nombre;

-- Prueba V06
SELECT * FROM vw_carreras_facultad ORDER BY id_facultad;


-- V07: vw_usuarios_por_rol
-- Descripcion: cuenta los usuarios que tiene cada rol.
-- Aplicacion: resumen para saber como esta repartido el personal del repositorio.
CREATE OR REPLACE VIEW vw_usuarios_por_rol AS
SELECT r.id_rol, r.nombre AS rol, COUNT(u.id_usuario) AS total_usuarios
FROM rol r
LEFT JOIN usuario u ON u.id_rol = r.id_rol
GROUP BY r.id_rol, r.nombre;

-- Prueba V07
SELECT * FROM vw_usuarios_por_rol ORDER BY id_rol;
