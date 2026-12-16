\echo '=== F01 fn_periodo_activo'
SELECT fn_periodo_activo();

\echo '=== F02 fn_total_categorias_periodo'
SELECT id_periodo, fn_total_categorias_periodo(id_periodo) AS total FROM periodo ORDER BY id_periodo LIMIT 5;

\echo '=== F03 fn_existe_categoria (una real y una falsa)'
SELECT fn_existe_categoria((SELECT nombre FROM categoria_documental ORDER BY id_categoria LIMIT 1)) AS existe_real, fn_existe_categoria('categoria que no existe zzz') AS existe_falsa;

\echo '=== F04 fn_estado_periodo'
SELECT id_periodo, nombre, fn_estado_periodo(id_periodo) AS estado FROM periodo ORDER BY id_periodo LIMIT 5;

\echo '=== T01 trg_validar_fechas_periodo (fechas invertidas, debe RECHAZAR)'
DO $$
BEGIN
  INSERT INTO periodo(nombre, fecha_inicio, fecha_fin) VALUES ('PRUEBA T01', '2030-09-01', '2030-03-01');
  RAISE NOTICE 'ERROR: el disparador NO rechazo las fechas invertidas';
EXCEPTION WHEN OTHERS THEN
  RAISE NOTICE 'Rechazado correctamente: %', SQLERRM;
END $$;

\echo '=== T02 trg_normalizar_categoria (nombre con espacios y minusculas)'
BEGIN;
INSERT INTO categoria_documental(nombre, descripcion) VALUES ('   prueba t02   ', 'temporal') RETURNING id_categoria, '[' || nombre || ']' AS nombre_guardado;
ROLLBACK;

\echo '=== C01 cur_categorias_por_periodo'
SELECT * FROM cur_categorias_por_periodo() LIMIT 5;

\echo '=== C03 cur_categorias_sin_uso (con una categoria temporal sin uso)'
BEGIN;
INSERT INTO categoria_documental(nombre, descripcion) VALUES ('Categoria sin uso demo', 'temporal');
SELECT * FROM cur_categorias_sin_uso();
SELECT * FROM vw_categorias_sin_uso;
ROLLBACK;

\echo '=== V01 a V04'
SELECT * FROM vw_periodos_estado LIMIT 3;
SELECT * FROM vw_categorias_por_periodo LIMIT 3;
SELECT * FROM vw_resumen_periodos LIMIT 3;

\echo '=== P01 sp_crear_periodo'
BEGIN;
CALL sp_crear_periodo('PRUEBA 2030-1', '2030-03-01', '2030-09-01');
SELECT * FROM vw_periodos_estado WHERE nombre = 'PRUEBA 2030-1';
ROLLBACK;

\echo '=== P02 sp_cerrar_periodo'
BEGIN;
CALL sp_crear_periodo('PRUEBA 2030-1', '2030-03-01', '2030-09-01');
SELECT id_periodo AS nuevo FROM periodo WHERE nombre = 'PRUEBA 2030-1' \gset
CALL sp_cerrar_periodo(:nuevo);
SELECT * FROM vw_periodos_estado WHERE id_periodo = :nuevo;
ROLLBACK;

\echo '=== P03 sp_reutilizar_categorias'
BEGIN;
CALL sp_crear_periodo('PRUEBA 2030-1', '2030-03-01', '2030-09-01');
SELECT id_periodo AS nuevo FROM periodo WHERE nombre = 'PRUEBA 2030-1' \gset
SELECT fn_total_categorias_periodo(:nuevo) AS antes;
CALL sp_reutilizar_categorias(5, :nuevo);
SELECT fn_total_categorias_periodo(:nuevo) AS despues;
ROLLBACK;

\echo '=== C02 cur_reutilizar_categorias'
BEGIN;
CALL sp_crear_periodo('PRUEBA 2030-1', '2030-03-01', '2030-09-01');
SELECT id_periodo AS nuevo FROM periodo WHERE nombre = 'PRUEBA 2030-1' \gset
SELECT cur_reutilizar_categorias(5, :nuevo) AS categorias_copiadas;
SELECT fn_total_categorias_periodo(:nuevo) AS total_en_periodo_nuevo;
ROLLBACK;
\echo '=== T03 trg_auditoria_periodo'
BEGIN;
UPDATE periodo SET nombre = 'PERIODO EDITADO' WHERE id_periodo = 1;
SELECT id_periodo, nombre AS nombre_anterior, estado, operacion FROM auditoria_periodo ORDER BY id_auditoria DESC LIMIT 1;
ROLLBACK;

\echo '=== T03 trg_auditoria_periodo'
BEGIN;
UPDATE periodo SET nombre = 'PERIODO EDITADO' WHERE id_periodo = 1;
SELECT id_periodo, nombre AS nombre_anterior, estado, operacion FROM auditoria_periodo ORDER BY id_auditoria DESC LIMIT 1;
ROLLBACK;
