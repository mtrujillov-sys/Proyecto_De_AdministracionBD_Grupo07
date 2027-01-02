/* 02_pruebas_acceso.sql
 * Pruebas de acceso autorizado, denegado y revocado - Repositorio de Tutorias (Grupo 07)
 *
 * Ejecutar completo con el dueno de la base (superusuario en Docker), despues de 01_roles_privilegios.sql.
 * Usa los datos de demo_software.sql. Muestra una sola tabla con el resultado de cada prueba.
 * No deja cambios: cada prueba cambia a la cuenta de prueba, ejecuta la operacion y la deshace.
 * Las mismas cuentas se prueban con conexion real en 03_sesiones_por_usuario.sql.
 */

DROP TABLE IF EXISTS pg_temp.resultado;
CREATE TEMP TABLE resultado (
    n         integer GENERATED ALWAYS AS IDENTITY,
    usuario   text,
    operacion text,
    esperado  text,
    obtenido  text,
    correcto  text,
    mensaje   text
);

CREATE OR REPLACE FUNCTION pg_temp.probar(p_usuario text, p_operacion text, p_esperado text, p_sql text)
RETURNS void
LANGUAGE plpgsql
AS $f$
DECLARE
    v_obtenido text;
    v_mensaje  text := '';
BEGIN
    BEGIN
        EXECUTE format('SET LOCAL ROLE %I', p_usuario);
        EXECUTE p_sql;
        RAISE EXCEPTION 'deshacer' USING ERRCODE = 'ZZ001';   -- salio bien: se deshace el cambio
    EXCEPTION
        WHEN SQLSTATE 'ZZ001' THEN
            v_obtenido := 'PERMITIDO';
        WHEN insufficient_privilege THEN                      -- 42501: permission denied
            v_obtenido := 'DENEGADO';
            v_mensaje  := SQLERRM;
        WHEN OTHERS THEN
            v_obtenido := 'ERROR';
            v_mensaje  := SQLSTATE || ' ' || SQLERRM;
    END;
    INSERT INTO resultado (usuario, operacion, esperado, obtenido, correcto, mensaje)
    VALUES (p_usuario, p_operacion, p_esperado, v_obtenido,
            CASE WHEN v_obtenido = p_esperado THEN 'SI' ELSE 'NO' END, v_mensaje);
END;
$f$;

DO $pruebas$
DECLARE
    -- Documento de ejemplo que sube el tutor en el periodo activo
    c_subir constant text := $q$
        WITH nuevo AS (
            INSERT INTO documento (titulo, nombre_archivo, ruta_archivo, tipo_archivo, tamano_bytes,
                                   id_usuario, id_periodo, id_categoria, id_carrera, asignacion_id, periodo_categoria_id)
            SELECT 'Prueba de privilegios', 'prueba.pdf', 'bd', 'PDF', 4,
                   a.id_usuario, a.id_periodo, pc.id_categoria, a.id_carrera, a.id, pc.id
            FROM asignacion_tutoria a
            JOIN periodo p ON p.id_periodo = a.id_periodo AND p.estado = 'ACTIVO'
            JOIN periodo_categoria pc ON pc.id_periodo = a.id_periodo
            LIMIT 1
            RETURNING id_documento)
        INSERT INTO documento_contenido (id_documento, contenido) SELECT id_documento, '%PDF'::bytea FROM nuevo$q$;
    v_doc    integer := (SELECT max(id_documento) FROM documento WHERE NOT anulado);
    v_per    integer := (SELECT id_periodo FROM periodo WHERE estado = 'ACTIVO');
    v_rol    integer := (SELECT id_rol FROM rol WHERE nombre = 'administrador general');
    c_anular text;
BEGIN
    IF v_doc IS NULL OR v_per IS NULL THEN
        RAISE EXCEPTION 'Faltan documentos o un periodo activo: ejecute antes sql/datos/demo_software.sql';
    END IF;
    c_anular := format('CALL sp_anular_documento(%s, ''Prueba de privilegios'')', v_doc);

    -- ---------- Administrador ----------
    PERFORM pg_temp.probar('usr_admin_prueba', 'Crear una facultad (P04)', 'PERMITIDO', $q$CALL sp_registrar_facultad('Facultad de prueba')$q$);
    PERFORM pg_temp.probar('usr_admin_prueba', 'Crear un periodo (P01)', 'PERMITIDO', $q$CALL sp_crear_periodo('Periodo de prueba', '2090-01-01', '2090-06-01')$q$);
    PERFORM pg_temp.probar('usr_admin_prueba', 'Registrar un usuario (P06, dispara T06)', 'PERMITIDO', format($q$CALL sp_registrar_usuario('Usuario Prueba', 'privilegios@prueba.edu.ec', %s, NULL)$q$, v_rol));
    PERFORM pg_temp.probar('usr_admin_prueba', 'Generar el resumen del periodo (P10)', 'PERMITIDO', format('CALL sp_resumen_periodo(%s)', v_per));
    PERFORM pg_temp.probar('usr_admin_prueba', 'Anular un documento (P09, dispara T10)', 'PERMITIDO', c_anular);
    PERFORM pg_temp.probar('usr_admin_prueba', 'Leer el hash de las contrasenas', 'DENEGADO', 'SELECT contrasena_hash FROM usuario');
    PERFORM pg_temp.probar('usr_admin_prueba', 'Borrar un documento', 'DENEGADO', format('DELETE FROM documento WHERE id_documento = %s', v_doc));
    PERFORM pg_temp.probar('usr_admin_prueba', 'Borrar el historial de auditoria', 'DENEGADO', 'DELETE FROM auditoria_usuario');
    PERFORM pg_temp.probar('usr_admin_prueba', 'Crear una tabla', 'DENEGADO', 'CREATE TABLE public.tabla_prueba (id int)');

    -- ---------- Coordinador ----------
    PERFORM pg_temp.probar('usr_coordinador_prueba', 'Ver documentos por carrera y periodo (V09)', 'PERMITIDO', 'SELECT * FROM vw_documentos_carrera_periodo');
    PERFORM pg_temp.probar('usr_coordinador_prueba', 'Consultar asignaciones con el nombre del tutor', 'PERMITIDO', 'SELECT u.nombres, a.semestre, a.paralelo FROM asignacion_tutoria a JOIN usuario u ON u.id_usuario = a.id_usuario');
    PERFORM pg_temp.probar('usr_coordinador_prueba', 'Leer correos de usuarios', 'DENEGADO', 'SELECT correo FROM usuario');
    PERFORM pg_temp.probar('usr_coordinador_prueba', 'Subir un documento', 'DENEGADO', c_subir);
    PERFORM pg_temp.probar('usr_coordinador_prueba', 'Anular un documento (P09)', 'DENEGADO', c_anular);
    PERFORM pg_temp.probar('usr_coordinador_prueba', 'Cerrar un periodo', 'DENEGADO', $q$UPDATE periodo SET estado = 'CERRADO'$q$);

    -- ---------- Tutor ----------
    PERFORM pg_temp.probar('usr_tutor_prueba', 'Ver las carpetas del periodo', 'PERMITIDO', 'SELECT c.nombre FROM periodo_categoria pc JOIN categoria_documental c USING (id_categoria) WHERE pc.activa');
    PERFORM pg_temp.probar('usr_tutor_prueba', 'Subir un documento con su archivo', 'PERMITIDO', c_subir);
    PERFORM pg_temp.probar('usr_tutor_prueba', 'Anular un documento (P09, dispara T10)', 'PERMITIDO', c_anular);
    PERFORM pg_temp.probar('usr_tutor_prueba', 'Cambiar el titulo de un documento', 'DENEGADO', format($q$UPDATE documento SET titulo = 'Otro' WHERE id_documento = %s$q$, v_doc));
    PERFORM pg_temp.probar('usr_tutor_prueba', 'Borrar un documento', 'DENEGADO', format('DELETE FROM documento WHERE id_documento = %s', v_doc));
    PERFORM pg_temp.probar('usr_tutor_prueba', 'Asignarse un curso', 'DENEGADO', $q$INSERT INTO asignacion_tutoria (id_usuario, id_periodo, id_carrera, semestre, paralelo) VALUES (1, 1, 1, 1, 'A')$q$);
    PERFORM pg_temp.probar('usr_tutor_prueba', 'Cambiar su rol (P07)', 'DENEGADO', 'CALL sp_cambiar_rol_usuario(1, 1)');
    PERFORM pg_temp.probar('usr_tutor_prueba', 'Crear un periodo (P01)', 'DENEGADO', $q$CALL sp_crear_periodo('Periodo de prueba', '2090-01-01', '2090-06-01')$q$);

    -- ---------- Auditor ----------
    PERFORM pg_temp.probar('usr_auditor_prueba', 'Leer el historial de documentos', 'PERMITIDO', 'SELECT * FROM auditoria_documento');
    PERFORM pg_temp.probar('usr_auditor_prueba', 'Reporte por tutor (cursor C10)', 'PERMITIDO', 'SELECT * FROM cur_reporte_por_tutor()');
    PERFORM pg_temp.probar('usr_auditor_prueba', 'Alterar el historial', 'DENEGADO', $q$UPDATE auditoria_documento SET operacion = 'X'$q$);
    PERFORM pg_temp.probar('usr_auditor_prueba', 'Abrir el contenido de un archivo', 'DENEGADO', 'SELECT contenido FROM documento_contenido');
    PERFORM pg_temp.probar('usr_auditor_prueba', 'Eliminar un usuario', 'DENEGADO', 'DELETE FROM usuario');

    -- ---------- Cuenta de la aplicacion ----------
    PERFORM pg_temp.probar('usr_app', 'Validar el inicio de sesion', 'PERMITIDO', $q$SELECT id_usuario FROM usuario WHERE correo = 'tutor1@prueba.edu.ec' AND contrasena_hash = crypt('x', contrasena_hash)$q$);
    PERFORM pg_temp.probar('usr_app', 'Subir un documento con su archivo', 'PERMITIDO', c_subir);
    PERFORM pg_temp.probar('usr_app', 'Anular un documento (P09)', 'PERMITIDO', c_anular);
    PERFORM pg_temp.probar('usr_app', 'Leer el historial de usuarios', 'DENEGADO', 'SELECT * FROM auditoria_usuario');
    PERFORM pg_temp.probar('usr_app', 'Crear roles de usuario en la tabla rol', 'DENEGADO', $q$INSERT INTO rol (nombre) VALUES ('superusuario')$q$);
    PERFORM pg_temp.probar('usr_app', 'Vaciar la tabla documento', 'DENEGADO', 'TRUNCATE documento CASCADE');
    PERFORM pg_temp.probar('usr_app', 'Eliminar la tabla documento', 'DENEGADO', 'DROP TABLE documento CASCADE');
END $pruebas$;

-- ============================================================
-- Revocacion: la misma operacion antes, despues del REVOKE y despues del GRANT
-- ============================================================
SELECT pg_temp.probar('usr_tutor_prueba', 'Ver formatos ANTES de revocar', 'PERMITIDO', 'SELECT id, nombre FROM formato');
REVOKE SELECT ON formato FROM rol_tutor;
SELECT pg_temp.probar('usr_tutor_prueba', 'Ver formatos DESPUES de REVOKE SELECT', 'DENEGADO', 'SELECT id, nombre FROM formato');
GRANT SELECT ON formato TO rol_tutor;
SELECT pg_temp.probar('usr_tutor_prueba', 'Ver formatos al devolver el permiso (GRANT)', 'PERMITIDO', 'SELECT id, nombre FROM formato');

REVOKE rol_auditor FROM usr_auditor_prueba;
SELECT pg_temp.probar('usr_auditor_prueba', 'Leer el historial al salir de rol_auditor', 'DENEGADO', 'SELECT * FROM auditoria_documento');
GRANT rol_auditor TO usr_auditor_prueba;
SELECT pg_temp.probar('usr_auditor_prueba', 'Leer el historial al volver a rol_auditor', 'PERMITIDO', 'SELECT * FROM auditoria_documento');

-- ============================================================
-- Resultado: la columna "correcto" debe decir SI en todas las filas
-- ============================================================
SELECT n, usuario, operacion, esperado, obtenido, correcto, mensaje FROM resultado ORDER BY n;
