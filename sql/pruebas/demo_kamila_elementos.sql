-- demo_kamila_elementos.sql
-- Demostración en vivo del elemento de Kamila: T07 trg_coordinador_unico_carrera,
-- junto con P06 sp_registrar_usuario y P07 sp_cambiar_rol_usuario.
--
-- Caso real: una carrera no puede tener dos coordinadores de carrera.
--
-- En el SQL Editor de Supabase: seleccionar cada paso y pulsar Run (Ctrl+Enter) para ejecutar solo ese paso.
-- Los pasos marcados con "ERROR ESPERADO" deben fallar: eso demuestra la validación.

-- ---------- Paso 1. Ver el coordinador actual de la carrera de Software ----------
SELECT u.id_usuario, u.nombres, u.correo, r.nombre AS rol, c.nombre AS carrera
FROM usuario u
JOIN rol r     ON r.id_rol = u.id_rol
JOIN carrera c ON c.id_carrera = u.id_carrera
WHERE r.nombre = 'coordinador de carrera' AND c.nombre ILIKE '%software%';
-- Resultado: 1 fila (Coordinación de Software)

-- ---------- Paso 2. Ver los ids de los roles ----------
SELECT id_rol, nombre FROM rol ORDER BY id_rol;

-- ---------- Paso 3. P06: registrar un usuario nuevo (tutor) en Software ----------
DO $$
DECLARE
    v_rol_tutor integer := (SELECT id_rol FROM rol WHERE nombre = 'tutor');
    v_carrera   integer := (SELECT id_carrera FROM carrera WHERE nombre ILIKE '%software%' ORDER BY id_carrera LIMIT 1);
BEGIN
    CALL sp_registrar_usuario('Usuario Demo Kamila', 'demo.kamila@prueba.edu.ec', v_rol_tutor, v_carrera);
END $$;
-- Resultado: DO (el usuario queda creado como tutor de Software)

-- ---------- Paso 4. Ver el usuario nuevo ----------
SELECT u.id_usuario, u.nombres, u.correo, r.nombre AS rol
FROM usuario u JOIN rol r ON r.id_rol = u.id_rol
WHERE u.correo = 'demo.kamila@prueba.edu.ec';

-- ---------- Paso 5. P07 + T07: intentar volverlo coordinador de carrera (ERROR ESPERADO) ----------
DO $$
DECLARE
    v_usuario   integer := (SELECT id_usuario FROM usuario WHERE correo = 'demo.kamila@prueba.edu.ec');
    v_rol_coord integer := (SELECT id_rol FROM rol WHERE nombre = 'coordinador de carrera');
BEGIN
    CALL sp_cambiar_rol_usuario(v_usuario, v_rol_coord);
END $$;
-- Resultado: ERROR: Esta carrera ya tiene un coordinador de carrera

-- ---------- Paso 6. Limpieza (después de la demostración) ----------
DELETE FROM usuario WHERE correo = 'demo.kamila@prueba.edu.ec';
