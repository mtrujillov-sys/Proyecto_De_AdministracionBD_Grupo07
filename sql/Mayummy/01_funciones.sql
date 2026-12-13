-- 01_funciones.sql
-- Funciones F08 a F10. Módulo Documentos (Mayummy)
-- Las pruebas están comentadas al final de cada elemento: se ejecutan una por una.

-- Paso previo: columnas para poder anular documentos sin borrarlos
ALTER TABLE documento
  ADD COLUMN IF NOT EXISTS anulado boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS motivo_anulacion text,
  ADD COLUMN IF NOT EXISTS fecha_anulacion timestamp;

-- F08. fn_total_documentos_tutor
CREATE OR REPLACE FUNCTION fn_total_documentos_tutor(p_usuario int)
RETURNS bigint
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
  v_total bigint;
BEGIN
  -- Cuenta los documentos del tutor que no están anulados
  SELECT count(*) INTO v_total
  FROM documento
  WHERE id_usuario = p_usuario AND NOT anulado;

  RETURN v_total;
END;
$$;

-- PRUEBA F08
-- SELECT nombres, fn_total_documentos_tutor(id_usuario) AS total
-- FROM usuario ORDER BY total DESC LIMIT 5;

-- F09. fn_porcentaje_cumplimiento
CREATE OR REPLACE FUNCTION fn_porcentaje_cumplimiento(p_periodo int, p_carrera int)
RETURNS numeric
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
  v_categorias int;
  v_cubiertas int;
BEGIN
  -- Total de categorías que tiene el periodo
  SELECT count(*) INTO v_categorias
  FROM periodo_categoria
  WHERE id_periodo = p_periodo;

  IF v_categorias = 0 THEN
    RETURN 0;
  END IF;

  -- Categorías que tienen al menos un documento en la carrera
  SELECT count(*) INTO v_cubiertas
  FROM periodo_categoria pc
  WHERE pc.id_periodo = p_periodo
    AND EXISTS (SELECT 1 FROM documento d
                WHERE d.id_periodo = pc.id_periodo
                  AND d.id_categoria = pc.id_categoria
                  AND d.id_carrera = p_carrera
                  AND NOT d.anulado);

  RETURN round(100.0 * v_cubiertas / v_categorias, 2);
END;
$$;

-- PRUEBA F09
-- SELECT p.nombre AS periodo, c.nombre AS carrera,
--        fn_porcentaje_cumplimiento(p.id_periodo, c.id_carrera) AS porcentaje
-- FROM periodo p CROSS JOIN carrera c ORDER BY porcentaje DESC LIMIT 10;

-- F10. fn_validar_extension
CREATE OR REPLACE FUNCTION fn_validar_extension(p_archivo text)
RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
  -- Un nombre vacío no es válido
  IF p_archivo IS NULL THEN
    RETURN false;
  END IF;

  -- Solo se permiten archivos PDF y DOCX
  IF LOWER(p_archivo) LIKE '%.pdf' OR LOWER(p_archivo) LIKE '%.docx' THEN
    RETURN true;
  END IF;

  RETURN false;
END;
$$;

-- PRUEBA F10
-- SELECT a, fn_validar_extension(a) AS permitido
-- FROM (VALUES ('informe.pdf'), ('ACTA.DOCX'), ('notas.xlsx'), ('virus.exe')) AS t(a);

