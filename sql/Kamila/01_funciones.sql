-- FUNCIONES DE KAMILA (F05, F06, F07)
-- Tablas: facultad, carrera, rol, usuario


-- F05: fn_nombre_completo_usuario
-- Descripcion: devuelve el nombre del usuario junto con su rol.
-- Aplicacion: se usa en reportes para saber quien es cada usuario y que rol tiene.
CREATE OR REPLACE FUNCTION fn_nombre_completo_usuario(p_usuario integer)
RETURNS text
LANGUAGE sql
AS $$
    SELECT CONCAT(u.nombres, ' - ', r.nombre)
    FROM usuario u
    INNER JOIN rol r ON r.id_rol = u.id_rol
    WHERE u.id_usuario = p_usuario;
$$;

-- Prueba F05
SELECT id_usuario, fn_nombre_completo_usuario(id_usuario) AS usuario_y_rol
FROM usuario
ORDER BY id_usuario;


-- F06: fn_contar_carreras_facultad
-- Descripcion: cuenta cuantas carreras tiene una facultad.
-- Aplicacion: sirve para los reportes por facultad y para saber si una facultad se puede eliminar.
CREATE OR REPLACE FUNCTION fn_contar_carreras_facultad(p_facultad integer)
RETURNS bigint
LANGUAGE sql
AS $$
    SELECT COUNT(*)
    FROM carrera
    WHERE id_facultad = p_facultad;
$$;

-- Prueba F06
SELECT id_facultad, nombre, fn_contar_carreras_facultad(id_facultad) AS total_carreras
FROM facultad
ORDER BY id_facultad;


-- F07: fn_validar_correo
-- Descripcion: devuelve true si el correo tiene un arroba, un punto despues y no tiene espacios.
-- Aplicacion: valida los correos antes de registrar un usuario (la usan T04 y P06).
CREATE OR REPLACE FUNCTION fn_validar_correo(p_correo text)
RETURNS boolean
LANGUAGE sql
AS $$
    SELECT p_correo LIKE '%@%.%'
       AND p_correo NOT LIKE '% %';
$$;

-- Prueba F07
SELECT fn_validar_correo('tutor1@prueba.edu.ec') AS correo_valido,
       fn_validar_correo('correo-sin-arroba') AS correo_invalido;
