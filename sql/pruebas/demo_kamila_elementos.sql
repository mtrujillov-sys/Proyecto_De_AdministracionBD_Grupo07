-- demo_kamila_elementos.sql · Elemento de Kamila: T07 trg_coordinador_unico_carrera
-- (con P06 sp_registrar_usuario y P07 sp_cambiar_rol_usuario)
-- Supabase no muestra los mensajes NOTICE: por eso cada paso termina con un SELECT que se ve en la tabla de resultados.
-- Cómo ejecutar: seleccionar TODO el bloque del paso (desde "Paso N" hasta antes del siguiente) y Ctrl+Enter.
-- Los pasos con ERROR ESPERADO deben mostrar el error en rojo.

-- ===== Paso 0. Comprobar que los elementos existen en Supabase =====
SELECT 'T07 trigger' AS elemento, tgname AS nombre FROM pg_trigger WHERE tgname = 'trg_coordinador_unico_carrera'
UNION ALL SELECT 'P06/P07 procedimiento', proname FROM pg_proc WHERE proname IN ('sp_registrar_usuario', 'sp_cambiar_rol_usuario');

-- ===== Paso 1. Ver el coordinador actual de Software =====
SELECT u.id_usuario, u.nombres, u.correo, r.nombre AS rol, c.nombre AS carrera
FROM usuario u
JOIN rol r     ON r.id_rol = u.id_rol
JOIN carrera c ON c.id_carrera = u.id_carrera
WHERE r.nombre = 'coordinador de carrera' AND c.nombre ILIKE '%software%';
-- Sale: 1 fila (Coordinación de Software)

-- ===== Paso 2. Ver los roles =====
SELECT id_rol, nombre FROM rol ORDER BY id_rol;

-- ===== Paso 3. P06: registrar un usuario nuevo (tutor) en Software =====
DO $$
DECLARE
    v_rol_tutor integer := (SELECT id_rol FROM rol WHERE nombre = 'tutor');
    v_carrera   integer := (SELECT id_carrera FROM carrera WHERE nombre ILIKE '%software%' ORDER BY id_carrera LIMIT 1);
BEGIN
    CALL sp_registrar_usuario('Usuario Demo Kamila', 'demo.kamila@prueba.edu.ec', v_rol_tutor, v_carrera);
END $$;
SELECT u.id_usuario, u.nombres, u.correo, r.nombre AS rol, c.nombre AS carrera
FROM usuario u JOIN rol r ON r.id_rol = u.id_rol JOIN carrera c ON c.id_carrera = u.id_carrera
WHERE u.correo = 'demo.kamila@prueba.edu.ec';
-- Sale: 1 fila, Usuario Demo Kamila, tutor, Software

-- ===== Paso 4. (opcional) Volver a ver el usuario nuevo =====
SELECT u.id_usuario, u.nombres, r.nombre AS rol
FROM usuario u JOIN rol r ON r.id_rol = u.id_rol
WHERE u.correo = 'demo.kamila@prueba.edu.ec';

-- ===== Paso 5. P07 + T07: volverlo coordinador de carrera (ERROR ESPERADO) =====
DO $$
DECLARE
    v_usuario   integer := (SELECT id_usuario FROM usuario WHERE correo = 'demo.kamila@prueba.edu.ec');
    v_rol_coord integer := (SELECT id_rol FROM rol WHERE nombre = 'coordinador de carrera');
BEGIN
    CALL sp_cambiar_rol_usuario(v_usuario, v_rol_coord);
END $$;
-- Sale: ERROR: Esta carrera ya tiene un coordinador de carrera

-- ===== Paso 6. Limpieza (después de la demostración) =====
DELETE FROM usuario WHERE correo = 'demo.kamila@prueba.edu.ec';
SELECT count(*) AS usuarios_demo_que_quedan FROM usuario WHERE correo = 'demo.kamila@prueba.edu.ec';
-- Sale: 0
