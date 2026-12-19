-- demo_roselyn_elementos.sql
-- Demostración en vivo del elemento crítico de Roselyn: P03 sp_reutilizar_categorias,
-- junto con P01 sp_crear_periodo, T01 trg_validar_fechas_periodo y V02 vw_categorias_por_periodo.
--
-- Caso real: al empezar un semestre nuevo, el administrador no vuelve a crear las carpetas una por una;
-- las copia del periodo anterior. Luego las ve en la app (Carpetas, eligiendo el periodo nuevo).
--
-- En el SQL Editor de Supabase: seleccionar cada paso y pulsar Run (Ctrl+Enter) para ejecutar solo ese paso.
-- Los pasos marcados con "ERROR ESPERADO" deben fallar: eso demuestra la validación.

-- ---------- Paso 1. T01: el disparador no deja guardar fechas al revés (ERROR ESPERADO) ----------
INSERT INTO periodo (nombre, fecha_inicio, fecha_fin)
VALUES ('Periodo con fechas malas', DATE '2030-06-30', DATE '2030-01-05');
-- Resultado: ERROR: La fecha fin (2030-01-05) debe ser mayor que la fecha inicio (2030-06-30)

-- ---------- Paso 2. P01: crear el periodo nuevo con el procedimiento ----------
CALL sp_crear_periodo('Demo 2030-1', DATE '2030-01-05', DATE '2030-06-30');
-- Resultado: NOTICE Periodo Demo 2030-1 creado con id ... (estado CERRADO: ya hay un periodo activo y solo puede haber uno)

-- Paso 2b. Si se repite, el procedimiento lo rechaza (ERROR ESPERADO)
CALL sp_crear_periodo('Demo 2030-1', DATE '2030-01-05', DATE '2030-06-30');
-- Resultado: ERROR: Ya existe un periodo con el nombre Demo 2030-1

-- ---------- Paso 3. Antes: el periodo nuevo no tiene carpetas ----------
SELECT * FROM vw_categorias_por_periodo WHERE periodo = 'Demo 2030-1';
-- Resultado: 0 filas

-- ---------- Paso 4. P03: copiar las carpetas del periodo activo al periodo nuevo ----------
DO $$
DECLARE
    v_origen  integer := (SELECT id_periodo FROM periodo WHERE estado = 'ACTIVO' AND nombre <> 'Demo 2030-1'
                          ORDER BY fecha_inicio DESC LIMIT 1);
    v_destino integer := (SELECT id_periodo FROM periodo WHERE nombre = 'Demo 2030-1');
BEGIN
    CALL sp_reutilizar_categorias(v_origen, v_destino);
END $$;
-- Resultado: NOTICE Categorias copiadas del periodo X al Y: 6
-- (CALL no acepta subconsultas como argumento; por eso se buscan los ids en un bloque DO)

-- ---------- Paso 5. Después: V02 muestra las carpetas copiadas ----------
SELECT * FROM vw_categorias_por_periodo WHERE periodo = 'Demo 2030-1';
-- Resultado: las mismas carpetas del periodo activo (Formato de sesión, Inicio de corte 1...)
-- En la app: Carpetas -> elegir el periodo "Demo 2030-1" -> aparecen las carpetas.

-- Paso 5b. Repetirlo no duplica nada (ON CONFLICT DO NOTHING)
DO $$
DECLARE
    v_origen  integer := (SELECT id_periodo FROM periodo WHERE estado = 'ACTIVO' AND nombre <> 'Demo 2030-1'
                          ORDER BY fecha_inicio DESC LIMIT 1);
    v_destino integer := (SELECT id_periodo FROM periodo WHERE nombre = 'Demo 2030-1');
BEGIN
    CALL sp_reutilizar_categorias(v_origen, v_destino);
END $$;
-- Resultado: NOTICE Categorias copiadas ...: 0

-- ---------- Paso 6. Limpieza (después de la demostración) ----------
DELETE FROM periodo_categoria WHERE id_periodo = (SELECT id_periodo FROM periodo WHERE nombre = 'Demo 2030-1');
DELETE FROM periodo WHERE nombre = 'Demo 2030-1';
