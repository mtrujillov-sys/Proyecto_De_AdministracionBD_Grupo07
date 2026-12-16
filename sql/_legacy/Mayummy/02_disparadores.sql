-- 02_disparadores.sql
-- Disparadores T08 a T10 (con sus funciones). Módulo Documentos (Mayummy)
-- Las pruebas están comentadas al final de cada elemento: se ejecutan una por una.

-- T08. trg_validar_documento
CREATE OR REPLACE FUNCTION trg_validar_documento()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  -- El documento necesita nombre de archivo y categoría
  IF NEW.nombre_archivo IS NULL OR TRIM(NEW.nombre_archivo) = '' OR NEW.id_categoria IS NULL THEN
    RAISE EXCEPTION 'El documento necesita nombre de archivo y categoría';
  END IF;

  -- La extensión debe ser permitida
  IF NOT fn_validar_extension(NEW.nombre_archivo) THEN
    RAISE EXCEPTION 'Extensión no permitida: %', NEW.nombre_archivo;
  END IF;

  RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_validar_documento
BEFORE INSERT ON documento
FOR EACH ROW EXECUTE FUNCTION trg_validar_documento();

-- PRUEBA T08
-- -- Debe dar error: la extensión .exe no está permitida
-- -- (se usa un periodo activo para que no actúe antes T10)
-- INSERT INTO documento (titulo, nombre_archivo, ruta_archivo, tipo_archivo,
--   tamano_bytes, id_usuario, id_periodo, id_categoria, id_carrera)
-- SELECT 'PRUEBA T08', 'virus.exe', 'uploads/virus.exe', 'PDF', 10,
--   d.id_usuario, d.id_periodo, d.id_categoria, d.id_carrera
-- FROM documento d JOIN periodo p USING (id_periodo)
-- WHERE p.estado = 'ACTIVO' LIMIT 1;

-- T09. trg_auditoria_documento
CREATE TABLE IF NOT EXISTS auditoria_documento (
  id_auditoria int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_documento int,
  operacion text,
  datos_anteriores jsonb,
  usuario_bd text DEFAULT current_user,
  fecha timestamp DEFAULT now()
);

CREATE OR REPLACE FUNCTION trg_auditoria_documento()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  -- Guarda cómo estaba el documento antes del cambio
  INSERT INTO auditoria_documento (id_documento, operacion, datos_anteriores)
  VALUES (OLD.id_documento, TG_OP, to_jsonb(OLD));

  RETURN NULL;
END;
$$;

CREATE OR REPLACE TRIGGER trg_auditoria_documento
AFTER UPDATE OR DELETE ON documento
FOR EACH ROW EXECUTE FUNCTION trg_auditoria_documento();

-- PRUEBA T09
-- -- Prueba con UPDATE
-- UPDATE documento SET titulo = 'PRUEBA MT editada'
-- WHERE id_documento = (SELECT max(id_documento) FROM documento WHERE titulo LIKE 'PRUEBA MT%');
-- SELECT * FROM auditoria_documento ORDER BY id_auditoria DESC;

-- PRUEBA T09 (DELETE)
-- -- Prueba con DELETE: se crea un documento de prueba, se borra y se revisa la auditoría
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
--   CALL sp_subir_documento('PRUEBA DEL', 'prueba_del.pdf', 1000,
--                           v_usuario, v_periodo, v_categoria, v_carrera);
-- END $$;
-- DELETE FROM documento WHERE titulo = 'PRUEBA DEL';
-- SELECT id_auditoria, id_documento, operacion,
--        datos_anteriores->>'titulo' AS titulo
-- FROM auditoria_documento ORDER BY id_auditoria DESC LIMIT 3;

-- T10. trg_bloquear_periodo_cerrado
CREATE OR REPLACE FUNCTION trg_bloquear_periodo_cerrado()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  v_estado text;
BEGIN
  SELECT estado INTO v_estado FROM periodo WHERE id_periodo = NEW.id_periodo;

  -- No se permiten documentos en periodos cerrados
  IF v_estado = 'CERRADO' THEN
    RAISE EXCEPTION 'No se pueden subir documentos a un periodo cerrado';
  END IF;

  RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_bloquear_periodo_cerrado
BEFORE INSERT ON documento
FOR EACH ROW EXECUTE FUNCTION trg_bloquear_periodo_cerrado();

-- PRUEBA T10
-- -- Debe dar error: el periodo elegido está cerrado
-- INSERT INTO documento (titulo, nombre_archivo, ruta_archivo, tipo_archivo,
--   tamano_bytes, id_usuario, id_periodo, id_categoria, id_carrera)
-- SELECT 'PRUEBA T10', 'tarde.pdf', 'uploads/tarde.pdf', 'PDF', 10,
--   d.id_usuario, p.id_periodo, d.id_categoria, d.id_carrera
-- FROM documento d CROSS JOIN periodo p WHERE p.estado = 'CERRADO' LIMIT 1;

