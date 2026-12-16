ALTER TABLE documento
  ADD COLUMN IF NOT EXISTS anulado boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS motivo_anulacion text,
  ADD COLUMN IF NOT EXISTS fecha_anulacion timestamp;

  CREATE OR REPLACE FUNCTION fn_total_documentos_tutor(p_usuario int)
RETURNS bigint LANGUAGE sql STABLE AS $$
  SELECT count(*) FROM documento WHERE id_usuario = p_usuario AND NOT anulado;
$$;
SELECT nombres, fn_total_documentos_tutor(id_usuario) AS total
FROM usuario ORDER BY total DESC LIMIT 5;

CREATE OR REPLACE FUNCTION fn_porcentaje_cumplimiento(p_periodo int, p_carrera int)
RETURNS numeric LANGUAGE sql STABLE AS $$
  SELECT COALESCE(round(100.0 * count(*) FILTER (WHERE EXISTS (
           SELECT 1 FROM documento d
           WHERE d.id_periodo = pc.id_periodo AND d.id_categoria = pc.id_categoria
             AND d.id_carrera = p_carrera AND NOT d.anulado))
         / NULLIF(count(*), 0), 2), 0)
  FROM periodo_categoria pc WHERE pc.id_periodo = p_periodo;
$$;

SELECT p.nombre AS periodo, c.nombre AS carrera,
       fn_porcentaje_cumplimiento(p.id_periodo, c.id_carrera) AS porcentaje
FROM periodo p CROSS JOIN carrera c ORDER BY porcentaje DESC LIMIT 10;

CREATE OR REPLACE FUNCTION fn_validar_extension(p_archivo text)
RETURNS boolean LANGUAGE sql IMMUTABLE AS $$
  SELECT COALESCE(lower(p_archivo) ~ '\.(pdf|docx)$', false);
$$;

SELECT a, fn_validar_extension(a) AS permitido
FROM (VALUES ('informe.pdf'), ('ACTA.DOCX'), ('notas.xlsx'), ('virus.exe')) AS t(a);

CREATE OR REPLACE VIEW vw_documentos_detalle AS
SELECT d.id_documento, d.titulo, d.nombre_archivo, u.nombres AS tutor,
       c.nombre AS categoria, p.nombre AS periodo, ca.nombre AS carrera,
       d.fecha_subida, d.anulado
FROM documento d
JOIN usuario u USING (id_usuario)
JOIN categoria_documental c USING (id_categoria)
JOIN periodo p USING (id_periodo)
JOIN carrera ca ON ca.id_carrera = d.id_carrera;

SELECT * FROM vw_documentos_detalle ORDER BY fecha_subida DESC LIMIT 10;

CREATE OR REPLACE VIEW vw_documentos_carrera_periodo AS
SELECT ca.nombre AS carrera, p.nombre AS periodo, count(*) AS total_documentos
FROM documento d
JOIN carrera ca USING (id_carrera)
JOIN periodo p USING (id_periodo)
WHERE NOT d.anulado
GROUP BY ca.id_carrera, ca.nombre, p.id_periodo, p.nombre;

SELECT * FROM vw_documentos_carrera_periodo ORDER BY total_documentos DESC;

CREATE OR REPLACE VIEW vw_ranking_tutores AS
SELECT rank() OVER (ORDER BY count(d.id_documento) DESC) AS puesto,
       u.nombres AS tutor, count(d.id_documento) AS total_documentos
FROM usuario u
JOIN rol r USING (id_rol)
LEFT JOIN documento d ON d.id_usuario = u.id_usuario AND NOT d.anulado
WHERE r.nombre = 'tutor'
GROUP BY u.id_usuario, u.nombres
ORDER BY puesto, tutor;

SELECT * FROM vw_ranking_tutores LIMIT 10;

CREATE OR REPLACE PROCEDURE sp_subir_documento(p_titulo text, p_archivo text,
  p_tamano int, p_usuario int, p_periodo int, p_categoria int, p_carrera int)
LANGUAGE plpgsql AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM periodo WHERE id_periodo = p_periodo AND estado = 'ACTIVO') THEN
    RAISE EXCEPTION 'El periodo no existe o no está activo';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM periodo_categoria
                 WHERE id_periodo = p_periodo AND id_categoria = p_categoria) THEN
    RAISE EXCEPTION 'La categoría no pertenece al periodo';
  END IF;
  IF NOT fn_validar_extension(p_archivo) THEN
    RAISE EXCEPTION 'Extensión no permitida: %', p_archivo;
  END IF;
  INSERT INTO documento (titulo, nombre_archivo, ruta_archivo, tipo_archivo,
    tamano_bytes, id_usuario, id_periodo, id_categoria, id_carrera)
  VALUES (p_titulo, p_archivo, 'uploads/' || p_archivo,
    upper(substring(p_archivo from '[^.]+$')), p_tamano,
    p_usuario, p_periodo, p_categoria, p_carrera);
END; $$;

DO $$ DECLARE u int; c int; p int; k int;
BEGIN
  SELECT id_usuario, id_carrera INTO u, c FROM usuario JOIN rol USING (id_rol)
  WHERE rol.nombre = 'tutor' AND id_carrera IS NOT NULL LIMIT 1;
  SELECT id_periodo, id_categoria INTO p, k FROM periodo_categoria
  JOIN periodo USING (id_periodo) WHERE estado = 'ACTIVO' LIMIT 1;
  CALL sp_subir_documento('PRUEBA MT', 'prueba_mt.pdf', 1000, u, p, k, c);
END $$;
SELECT * FROM documento WHERE titulo = 'PRUEBA MT';

CREATE OR REPLACE PROCEDURE sp_anular_documento(p_documento int, p_motivo text)
LANGUAGE plpgsql AS $$
BEGIN
  UPDATE documento SET anulado = true, motivo_anulacion = p_motivo, fecha_anulacion = now()
  WHERE id_documento = p_documento AND NOT anulado;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'El documento no existe o ya está anulado';
  END IF;
END; $$;

DO $$ DECLARE d int;
BEGIN
  SELECT max(id_documento) INTO d FROM documento WHERE titulo = 'PRUEBA MT';
  CALL sp_anular_documento(d, 'Archivo de prueba');
END $$;
SELECT id_documento, titulo, anulado, motivo_anulacion, fecha_anulacion
FROM documento WHERE titulo = 'PRUEBA MT';

CREATE TABLE IF NOT EXISTS resumen_periodo (id_periodo int, carrera text,
  categoria text, total_documentos bigint, cumplimiento numeric,
  generado timestamp DEFAULT now());

CREATE OR REPLACE PROCEDURE sp_resumen_periodo(p_periodo int)
LANGUAGE plpgsql AS $$
BEGIN
  DELETE FROM resumen_periodo WHERE id_periodo = p_periodo;
  INSERT INTO resumen_periodo (id_periodo, carrera, categoria, total_documentos, cumplimiento)
  SELECT p_periodo, ca.nombre, c.nombre, count(*),
         fn_porcentaje_cumplimiento(p_periodo, ca.id_carrera)
  FROM documento d
  JOIN carrera ca USING (id_carrera)
  JOIN categoria_documental c USING (id_categoria)
  WHERE d.id_periodo = p_periodo AND NOT d.anulado
  GROUP BY ca.id_carrera, ca.nombre, c.id_categoria, c.nombre;
END; $$;

DO $$ DECLARE p int;
BEGIN
  SELECT id_periodo INTO p FROM documento WHERE NOT anulado LIMIT 1;
  CALL sp_resumen_periodo(p);
END $$;
SELECT * FROM resumen_periodo;

CREATE OR REPLACE FUNCTION cur_documentos_por_categoria(p_periodo int)
RETURNS TABLE(categoria text, total int) LANGUAGE plpgsql AS $$
DECLARE
  c CURSOR FOR SELECT cd.nombre::text AS nom FROM documento d
    JOIN categoria_documental cd USING (id_categoria)
    WHERE d.id_periodo = p_periodo AND NOT d.anulado ORDER BY cd.nombre;
  f record; actual text; n int := 0;
BEGIN
  OPEN c;
  LOOP
    FETCH c INTO f; EXIT WHEN NOT FOUND;
    IF actual IS NOT NULL AND actual <> f.nom THEN
      categoria := actual; total := n; RETURN NEXT; n := 0;
    END IF;
    actual := f.nom; n := n + 1;
  END LOOP;
  CLOSE c;
  IF actual IS NOT NULL THEN categoria := actual; total := n; RETURN NEXT; END IF;
END; $$;

SELECT * FROM cur_documentos_por_categoria(
  (SELECT id_periodo FROM documento WHERE NOT anulado LIMIT 1));

  CREATE OR REPLACE FUNCTION cur_categorias_sin_documentos(p_periodo int)
RETURNS TABLE(carrera text, categoria text) LANGUAGE plpgsql AS $$
DECLARE
  c CURSOR FOR SELECT ca.id_carrera, ca.nombre AS nom_ca, cd.id_categoria, cd.nombre AS nom_cat
    FROM carrera ca CROSS JOIN periodo_categoria pc
    JOIN categoria_documental cd USING (id_categoria)
    WHERE pc.id_periodo = p_periodo AND ca.activa ORDER BY ca.nombre, cd.nombre;
  f record;
BEGIN
  OPEN c;
  LOOP
    FETCH c INTO f; EXIT WHEN NOT FOUND;
    IF NOT EXISTS (SELECT 1 FROM documento d WHERE d.id_periodo = p_periodo
        AND d.id_carrera = f.id_carrera AND d.id_categoria = f.id_categoria
        AND NOT d.anulado) THEN
      carrera := f.nom_ca; categoria := f.nom_cat; RETURN NEXT;
    END IF;
  END LOOP;
  CLOSE c;
END; $$;

SELECT * FROM cur_categorias_sin_documentos(
  (SELECT id_periodo FROM periodo WHERE estado = 'ACTIVO' LIMIT 1));

  CREATE OR REPLACE FUNCTION cur_documentos_duplicados()
RETURNS TABLE(id_documento int, archivo text, id_tutor int, id_periodo int)
LANGUAGE plpgsql AS $$
DECLARE
  c CURSOR FOR SELECT d.id_documento AS id, d.nombre_archivo AS arch,
      d.id_usuario AS usu, d.id_periodo AS per
    FROM documento d WHERE NOT d.anulado
    ORDER BY d.id_usuario, d.id_periodo, lower(d.nombre_archivo), d.id_documento;
  f record; ant record; hay boolean := false;
BEGIN
  OPEN c;
  LOOP
    FETCH c INTO f; EXIT WHEN NOT FOUND;
    IF hay THEN
      IF f.usu = ant.usu AND f.per = ant.per AND lower(f.arch) = lower(ant.arch) THEN
        id_documento := f.id; archivo := f.arch; id_tutor := f.usu; id_periodo := f.per;
        RETURN NEXT;
      END IF;
    END IF;
    ant := f; hay := true;
  END LOOP;
  CLOSE c;
END; $$;

SELECT * FROM cur_documentos_duplicados();

CREATE OR REPLACE FUNCTION cur_reporte_por_tutor()
RETURNS TABLE(tutor text, total bigint, observacion text) LANGUAGE plpgsql AS $$
DECLARE
  c CURSOR FOR SELECT u.id_usuario, u.nombres FROM usuario u
    JOIN rol r USING (id_rol) WHERE r.nombre = 'tutor' ORDER BY u.nombres;
  f record;
BEGIN
  OPEN c;
  LOOP
    FETCH c INTO f; EXIT WHEN NOT FOUND;
    tutor := f.nombres;
    total := fn_total_documentos_tutor(f.id_usuario);
    observacion := CASE WHEN total = 0 THEN 'Sin documentos' ELSE 'Con documentos' END;
    RETURN NEXT;
  END LOOP;
  CLOSE c;
END; $$;

SELECT * FROM cur_reporte_por_tutor();

CREATE OR REPLACE FUNCTION trg_validar_documento()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.nombre_archivo IS NULL OR trim(NEW.nombre_archivo) = '' OR NEW.id_categoria IS NULL THEN
    RAISE EXCEPTION 'El documento necesita nombre de archivo y categoría';
  END IF;
  IF NOT fn_validar_extension(NEW.nombre_archivo) THEN
    RAISE EXCEPTION 'Extensión no permitida: %', NEW.nombre_archivo;
  END IF;
  RETURN NEW;
END; $$;

CREATE OR REPLACE TRIGGER trg_validar_documento
BEFORE INSERT ON documento
FOR EACH ROW EXECUTE FUNCTION trg_validar_documento();

INSERT INTO documento (titulo, nombre_archivo, ruta_archivo, tipo_archivo,
  tamano_bytes, id_usuario, id_periodo, id_categoria, id_carrera)
SELECT 'PRUEBA T08', 'virus.exe', 'uploads/virus.exe', 'PDF', 10,
  id_usuario, id_periodo, id_categoria, id_carrera FROM documento LIMIT 1;

  CREATE TABLE IF NOT EXISTS auditoria_documento (
  id_auditoria int GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  id_documento int, operacion text, datos_anteriores jsonb,
  usuario_bd text DEFAULT current_user, fecha timestamp DEFAULT now());

CREATE OR REPLACE FUNCTION trg_auditoria_documento()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO auditoria_documento (id_documento, operacion, datos_anteriores)
  VALUES (OLD.id_documento, TG_OP, to_jsonb(OLD));
  RETURN NULL;
END; $$;

CREATE OR REPLACE TRIGGER trg_auditoria_documento
AFTER UPDATE OR DELETE ON documento
FOR EACH ROW EXECUTE FUNCTION trg_auditoria_documento();

UPDATE documento SET titulo = 'PRUEBA MT editada'
WHERE id_documento = (SELECT max(id_documento) FROM documento WHERE titulo LIKE 'PRUEBA MT%');
SELECT * FROM auditoria_documento ORDER BY id_auditoria DESC;

CREATE OR REPLACE FUNCTION trg_bloquear_periodo_cerrado()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF EXISTS (SELECT 1 FROM periodo WHERE id_periodo = NEW.id_periodo AND estado = 'CERRADO') THEN
    RAISE EXCEPTION 'No se pueden subir documentos a un periodo cerrado';
  END IF;
  RETURN NEW;
END; $$;

CREATE OR REPLACE TRIGGER trg_bloquear_periodo_cerrado
BEFORE INSERT ON documento
FOR EACH ROW EXECUTE FUNCTION trg_bloquear_periodo_cerrado();

INSERT INTO documento (titulo, nombre_archivo, ruta_archivo, tipo_archivo,
  tamano_bytes, id_usuario, id_periodo, id_categoria, id_carrera)
SELECT 'PRUEBA T10', 'tarde.pdf', 'uploads/tarde.pdf', 'PDF', 10,
  d.id_usuario, p.id_periodo, d.id_categoria, d.id_carrera
FROM documento d CROSS JOIN periodo p WHERE p.estado = 'CERRADO' LIMIT 1;
