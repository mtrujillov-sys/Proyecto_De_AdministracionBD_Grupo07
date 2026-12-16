-- PROCEDIMIENTOS ALMACENADOS DE KAMILA (P04, P05, P06, P07)
-- Necesita fn_validar_correo (archivo 01) y trg_auditoria_usuario (archivo 02).
-- Cada procedimiento se prueba con CALL y luego con un SELECT.


-- P04: sp_registrar_facultad
-- Descripcion: registra una facultad nueva si el nombre no existe.
-- Aplicacion: alta de facultades sin duplicados.
CREATE OR REPLACE PROCEDURE sp_registrar_facultad(p_nombre text)
LANGUAGE plpgsql
AS $$
BEGIN
    IF EXISTS (SELECT 1 FROM facultad WHERE nombre = p_nombre) THEN
        RAISE EXCEPTION 'La facultad ya existe';
    END IF;

    INSERT INTO facultad (nombre) VALUES (p_nombre);
END;
$$;

-- Prueba P04
CALL sp_registrar_facultad('Facultad Prueba KC');
SELECT * FROM facultad WHERE nombre = 'Facultad Prueba KC';


-- P05: sp_registrar_carrera
-- Descripcion: registra una carrera dentro de una facultad que exista.
-- Aplicacion: alta de carreras cuidando la relacion con facultad.
CREATE OR REPLACE PROCEDURE sp_registrar_carrera(p_id_facultad integer, p_nombre text)
LANGUAGE plpgsql
AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM facultad WHERE id_facultad = p_id_facultad) THEN
        RAISE EXCEPTION 'La facultad no existe';
    END IF;

    INSERT INTO carrera (id_facultad, nombre) VALUES (p_id_facultad, p_nombre);
END;
$$;

-- Prueba P05 (un CALL no acepta un SELECT adentro, por eso se guarda el id en una variable)
DO $$
DECLARE
    v_facultad integer;
BEGIN
    SELECT id_facultad INTO v_facultad FROM facultad WHERE nombre = 'Facultad Prueba KC';
    CALL sp_registrar_carrera(v_facultad, 'Carrera Prueba KC');
END;
$$;

SELECT c.id_carrera, c.nombre AS carrera, f.nombre AS facultad
FROM carrera c
INNER JOIN facultad f ON f.id_facultad = c.id_facultad
WHERE c.nombre = 'Carrera Prueba KC';


-- P06: sp_registrar_usuario
-- Descripcion: registra un usuario con su rol y carrera. Valida el correo, que el rol
-- exista y que el coordinador de carrera y el tutor tengan carrera.
-- Aplicacion: alta de usuarios cumpliendo las reglas de cada rol.
CREATE OR REPLACE PROCEDURE sp_registrar_usuario(p_nombres text, p_correo text,
                                                 p_id_rol integer, p_id_carrera integer)
LANGUAGE plpgsql
AS $$
DECLARE
    v_rol text;
BEGIN
    IF NOT fn_validar_correo(p_correo) THEN
        RAISE EXCEPTION 'El correo no es valido';
    END IF;

    SELECT nombre INTO v_rol FROM rol WHERE id_rol = p_id_rol;
    IF v_rol IS NULL THEN
        RAISE EXCEPTION 'El rol no existe';
    END IF;

    IF v_rol IN ('coordinador de carrera', 'tutor') AND p_id_carrera IS NULL THEN
        RAISE EXCEPTION 'Este rol necesita una carrera';
    END IF;

    INSERT INTO usuario (nombres, correo, id_rol, id_carrera)
    VALUES (p_nombres, p_correo, p_id_rol, p_id_carrera);
END;
$$;

-- Prueba P06 (la carrera 5 no tiene coordinador, el rol 2 es coordinador de carrera)
CALL sp_registrar_usuario('Usuario Prueba KC', 'usuario.kc@prueba.edu.ec', 2, 5);
SELECT * FROM vw_usuarios_rol_carrera WHERE correo = 'usuario.kc@prueba.edu.ec';


-- P07: sp_cambiar_rol_usuario
-- Descripcion: cambia el rol de un usuario si el rol existe. El registro del cambio
-- lo deja el trigger trg_auditoria_usuario (T06).
-- Aplicacion: cambios de rol con historial.
CREATE OR REPLACE PROCEDURE sp_cambiar_rol_usuario(p_id_usuario integer, p_id_rol integer)
LANGUAGE plpgsql
AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM rol WHERE id_rol = p_id_rol) THEN
        RAISE EXCEPTION 'El rol no existe';
    END IF;

    UPDATE usuario SET id_rol = p_id_rol WHERE id_usuario = p_id_usuario;
END;
$$;

-- Prueba P07 (pasa de coordinador de carrera, rol 2, a tutor, rol 4)
-- Antes
SELECT id_usuario, nombres, id_rol FROM usuario WHERE correo = 'usuario.kc@prueba.edu.ec';

DO $$
DECLARE
    v_usuario integer;
BEGIN
    SELECT id_usuario INTO v_usuario FROM usuario WHERE correo = 'usuario.kc@prueba.edu.ec';
    CALL sp_cambiar_rol_usuario(v_usuario, 4);
END;
$$;

-- Despues
SELECT id_usuario, nombres, id_rol FROM usuario WHERE correo = 'usuario.kc@prueba.edu.ec';

-- Historial que dejo el trigger
SELECT accion, rol_anterior, rol_nuevo, fecha
FROM auditoria_usuario
WHERE correo_nuevo = 'usuario.kc@prueba.edu.ec' OR correo_anterior = 'usuario.kc@prueba.edu.ec'
ORDER BY id_auditoria;


-- Limpieza de los datos de prueba (al final y en este orden)
-- DELETE FROM usuario WHERE correo = 'usuario.kc@prueba.edu.ec';
-- DELETE FROM carrera WHERE nombre = 'Carrera Prueba KC';
-- DELETE FROM facultad WHERE nombre = 'Facultad Prueba KC';
