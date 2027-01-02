-- demo_roselyn_elementos.sql · Elemento principal de Roselyn: P03 sp_reutilizar_categorias
-- (con P01 sp_crear_periodo, T01 trg_validar_fechas_periodo y V02 vw_categorias_por_periodo)
-- Supabase no muestra los mensajes NOTICE: por eso cada paso termina con un SELECT que se ve en la tabla de resultados.
-- Cómo ejecutar: seleccionar TODO el bloque del paso (desde "Paso N" hasta antes del siguiente) y Ctrl+Enter.
-- Los pasos con ERROR ESPERADO deben mostrar el error en rojo.

-- ===== Paso 0. Comprobar que los elementos existen en Supabase (debe salir 1 fila por elemento) =====
SELECT 'T01 trigger' AS elemento, tgname AS nombre FROM pg_trigger WHERE tgname = 'trg_validar_fechas_periodo'
UNION ALL SELECT 'P01/P03 procedimiento', proname FROM pg_proc WHERE proname IN ('sp_crear_periodo', 'sp_reutilizar_categorias')
UNION ALL SELECT 'V02 vista', viewname FROM pg_views WHERE viewname = 'vw_categorias_por_periodo';

-- ===== Paso 1. T01: guardar un periodo con las fechas al revés (ERROR ESPERADO) =====
INSERT INTO periodo (nombre, fecha_inicio, fecha_fin)
VALUES ('Periodo con fechas malas', DATE '2030-06-30', DATE '2030-01-05');
-- Sale: ERROR: La fecha fin (2030-01-05) debe ser mayor que la fecha inicio (2030-06-30)

-- ===== Paso 2. P01: crear el periodo nuevo =====
CALL sp_crear_periodo('Demo 2030-1', DATE '2030-01-05', DATE '2030-06-30');
SELECT id_periodo, nombre, fecha_inicio, fecha_fin, estado FROM periodo WHERE nombre = 'Demo 2030-1';
-- Sale: 1 fila, Demo 2030-1 en estado CERRADO (solo puede haber un periodo activo)

-- ===== Paso 2b. P01 otra vez con el mismo nombre (ERROR ESPERADO) =====
CALL sp_crear_periodo('Demo 2030-1', DATE '2030-01-05', DATE '2030-06-30');
-- Sale: ERROR: Ya existe un periodo con el nombre Demo 2030-1

-- ===== Paso 3. V02: el periodo nuevo todavía no tiene carpetas =====
SELECT count(*) AS carpetas_del_periodo_nuevo FROM vw_categorias_por_periodo WHERE periodo = 'Demo 2030-1';
-- Sale: 0

-- ===== Paso 4. P03: copiar las carpetas del periodo activo al nuevo =====
DO $$
DECLARE
    v_origen  integer := (SELECT id_periodo FROM periodo WHERE estado = 'ACTIVO' AND nombre <> 'Demo 2030-1'
                          ORDER BY fecha_inicio DESC LIMIT 1);
    v_destino integer := (SELECT id_periodo FROM periodo WHERE nombre = 'Demo 2030-1');
BEGIN
    CALL sp_reutilizar_categorias(v_origen, v_destino);
END $$;
SELECT count(*) AS carpetas_copiadas FROM vw_categorias_por_periodo WHERE periodo = 'Demo 2030-1';
-- Sale: 6

-- ===== Paso 5. V02: ver las carpetas copiadas =====
SELECT * FROM vw_categorias_por_periodo WHERE periodo = 'Demo 2030-1';
-- Sale: las 6 carpetas (Formato de sesión, Inicio de corte 1...). En la app: Carpetas, periodo "Demo 2030-1".

-- ===== Paso 5b. P03 otra vez: no duplica nada =====
DO $$
DECLARE
    v_origen  integer := (SELECT id_periodo FROM periodo WHERE estado = 'ACTIVO' AND nombre <> 'Demo 2030-1'
                          ORDER BY fecha_inicio DESC LIMIT 1);
    v_destino integer := (SELECT id_periodo FROM periodo WHERE nombre = 'Demo 2030-1');
BEGIN
    CALL sp_reutilizar_categorias(v_origen, v_destino);
END $$;
SELECT count(*) AS carpetas_despues_de_repetir FROM vw_categorias_por_periodo WHERE periodo = 'Demo 2030-1';
-- Sale: 6 (siguen siendo 6, no se duplicaron)

-- ===== Paso 6. Limpieza (después de la demostración) =====
DELETE FROM periodo_categoria WHERE id_periodo IN (SELECT id_periodo FROM periodo WHERE nombre IN ('Demo 2030-1', 'Periodo con fechas malas'));
DELETE FROM periodo WHERE nombre IN ('Demo 2030-1', 'Periodo con fechas malas');
SELECT count(*) AS periodos_demo_que_quedan FROM periodo WHERE nombre IN ('Demo 2030-1', 'Periodo con fechas malas');
-- Sale: 0
