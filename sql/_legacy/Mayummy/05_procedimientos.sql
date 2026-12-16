-- 05_procedimientos.sql
-- Procedimientos P08 a P10 (los P01 a P07 se agregan al juntar el script de las tres). Módulo Documentos (Mayummy)
-- Las pruebas están comentadas al final de cada elemento: se ejecutan una por una.

-- P08. sp_subir_documento
CREATE OR REPLACE PROCEDURE sp_subir_documento(
  p_titulo text, p_archivo text, p_tamano int,
  p_usuario int, p_periodo int, p_categoria int, p_carrera int)
LANGUAGE plpgsql
AS $$
DECLARE
  v_tipo text;
BEGIN
  -- El periodo debe existir y estar activo
  IF NOT EXISTS (SELECT 1 FROM periodo
                 WHERE id_periodo = p_periodo AND estado = 'ACTIVO') THEN
    RAISE EXCEPTION 'El periodo no existe o no está activo';
  END IF;

  -- La categoría debe pertenecer al periodo
  IF NOT EXISTS (SELECT 1 FROM periodo_categoria
                 WHERE id_periodo = p_periodo AND id_categoria = p_categoria) THEN
    RAISE EXCEPTION 'La categoría no pertenece al periodo';
  END IF;

  -- La extensión debe ser permitida
  IF NOT fn_validar_extension(p_archivo) THEN
    RAISE EXCEPTION 'Extensión no permitida: %', p_archivo;
  END IF;

  -- Se define el tipo según el final del nombre
  IF LOWER(RIGHT(p_archivo, 5)) = '.docx' THEN
    v_tipo := 'DOCX';
  ELSE
    v_tipo := 'PDF';
  END IF;

  INSERT INTO documento (titulo, nombre_archivo, ruta_archivo, tipo_archivo,
                         tamano_bytes, id_usuario, id_periodo, id_categoria, id_carrera)
  VALUES (p_titulo, p_archivo, 'uploads/' || p_archivo, v_tipo,
          p_tamano, p_usuario, p_periodo, p_categoria, p_carrera);
END;
$$;

-- PRUEBA P08
-- DO $$
-- DECLARE
--   v_usuario int;
--   v_carrera int;
--   v_periodo int;
--   v_categoria int;
-- BEGIN
--   SELECT id_usuario, id_carrera INTO v_usuario, v_carrera
--   FROM usuario JOIN rol USING (id_rol)
--   WHERE rol.nombre = 'tutor' AND id_carrera IS NOT NULL LIMIT 1;
--
--   SELECT id_periodo, id_categoria INTO v_periodo, v_categoria
--   FROM periodo_categoria JOIN periodo USING (id_periodo)
--   WHERE estado = 'ACTIVO' LIMIT 1;
--
--   CALL sp_subir_documento('PRUEBA MT', 'prueba_mt.pdf', 1000,
--                           v_usuario, v_periodo, v_categoria, v_carrera);
-- END $$;
-- SELECT * FROM documento WHERE titulo = 'PRUEBA MT';

-- P09. sp_anular_documento
CREATE OR REPLACE PROCEDURE sp_anular_documento(p_documento int, p_motivo text)
LANGUAGE plpgsql
AS $$
BEGIN
  -- Se marca como anulado, no se borra
  UPDATE documento
  SET anulado = true, motivo_anulacion = p_motivo, fecha_anulacion = now()
  WHERE id_documento = p_documento AND NOT anulado;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'El documento no existe o ya está anulado';
  END IF;
END;
$$;

-- PRUEBA P09
-- DO $$
-- DECLARE
--   v_documento int;
-- BEGIN
--   SELECT max(id_documento) INTO v_documento
--   FROM documento WHERE titulo = 'PRUEBA MT' AND NOT anulado;
--
--   CALL sp_anular_documento(v_documento, 'Archivo de prueba');
-- END $$;
-- SELECT id_documento, titulo, anulado, motivo_anulacion, fecha_anulacion
-- FROM documento WHERE titulo = 'PRUEBA MT';

-- P10. sp_resumen_periodo
CREATE TABLE IF NOT EXISTS resumen_periodo (
  id_periodo int,
  carrera text,
  categoria text,
  total_documentos bigint,
  cumplimiento numeric,
  generado timestamp DEFAULT now()
);

CREATE OR REPLACE PROCEDURE sp_resumen_periodo(p_periodo int)
LANGUAGE plpgsql
AS $$
BEGIN
  -- Se borra el resumen anterior del periodo y se vuelve a generar
  DELETE FROM resumen_periodo WHERE id_periodo = p_periodo;

  INSERT INTO resumen_periodo (id_periodo, carrera, categoria,
                               total_documentos, cumplimiento)
  SELECT p_periodo, ca.nombre, c.nombre, count(*),
         fn_porcentaje_cumplimiento(p_periodo, ca.id_carrera)
  FROM documento d
  JOIN carrera ca USING (id_carrera)
  JOIN categoria_documental c USING (id_categoria)
  WHERE d.id_periodo = p_periodo AND NOT d.anulado
  GROUP BY ca.id_carrera, ca.nombre, c.id_categoria, c.nombre;
END;
$$;

-- PRUEBA P10
-- DO $$
-- DECLARE
--   v_periodo int;
-- BEGIN
--   SELECT id_periodo INTO v_periodo FROM documento WHERE NOT anulado LIMIT 1;
--   CALL sp_resumen_periodo(v_periodo);
-- END $$;
-- SELECT * FROM resumen_periodo;

