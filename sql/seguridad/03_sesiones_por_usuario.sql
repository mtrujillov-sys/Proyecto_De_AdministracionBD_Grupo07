/* 03_sesiones_por_usuario.sql
 * Las mismas reglas, probadas con conexiones reales - Repositorio de Tutorias (Grupo 07)
 *
 * Cada bloque se ejecuta CONECTADO con la cuenta que dice su titulo (no con el dueno).
 * En pgAdmin: seleccionar una sentencia y presionar F5. Los errores "permiso denegado"
 * ("permission denied") son el resultado esperado en las sentencias marcadas DENEGADO.
 * BEGIN ... ROLLBACK deshace el cambio, asi las pruebas no dejan datos.
 */

-- >>> usr_admin_prueba
SELECT current_user;
-- PERMITIDO: registrar una facultad
BEGIN; CALL sp_registrar_facultad('Facultad de prueba'); SELECT nombre FROM facultad WHERE nombre = 'Facultad de prueba'; ROLLBACK;
-- DENEGADO: leer el hash de las contrasenas
SELECT contrasena_hash FROM usuario;
-- DENEGADO: borrar el historial
DELETE FROM auditoria_usuario;

-- >>> usr_coordinador_prueba
SELECT current_user;
-- PERMITIDO: seguimiento de documentos por carrera y periodo
SELECT * FROM vw_documentos_carrera_periodo LIMIT 5;
-- DENEGADO: cerrar un periodo
UPDATE periodo SET estado = 'CERRADO';
-- DENEGADO: leer correos
SELECT correo FROM usuario;

-- >>> usr_tutor_prueba
SELECT current_user;
-- PERMITIDO: consultar los formatos
SELECT id, nombre FROM formato;
-- PERMITIDO: anular un documento con el procedimiento almacenado
BEGIN; DO $$ DECLARE v integer := (SELECT max(id_documento) FROM documento WHERE NOT anulado); BEGIN CALL sp_anular_documento(v, 'Prueba'); END $$; SELECT id_documento, anulado, motivo_anulacion FROM documento WHERE motivo_anulacion = 'Prueba'; ROLLBACK;
-- DENEGADO: cambiar el titulo de un documento
UPDATE documento SET titulo = 'Otro';
-- DENEGADO: borrar documentos
DELETE FROM documento;

-- >>> usr_auditor_prueba
SELECT current_user;
-- PERMITIDO: reporte por tutor
SELECT * FROM cur_reporte_por_tutor() LIMIT 5;
-- DENEGADO: alterar el historial
UPDATE auditoria_documento SET operacion = 'X';

-- >>> usr_app
SELECT current_user;
-- PERMITIDO: resumen que muestra el Panel
SELECT (SELECT count(*) FROM usuario) AS usuarios, (SELECT count(*) FROM documento) AS documentos;
-- DENEGADO: leer el historial
SELECT * FROM auditoria_usuario;
-- DENEGADO: eliminar una tabla
DROP TABLE documento;
