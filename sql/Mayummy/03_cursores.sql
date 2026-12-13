-- 03_cursores.sql
-- Cursores C07 a C10. Módulo Documentos (Mayummy)
-- Las pruebas están comentadas al final de cada elemento: se ejecutan una por una.

-- C07. cur_documentos_por_categoria
CREATE OR REPLACE FUNCTION cur_documentos_por_categoria(p_periodo int)
RETURNS TABLE(categoria text, total int)
LANGUAGE plpgsql
AS $$
DECLARE
  cur_docs CURSOR FOR
    SELECT cd.nombre::text AS nom
    FROM documento d
    JOIN categoria_documental cd USING (id_categoria)
    WHERE d.id_periodo = p_periodo AND NOT d.anulado
    ORDER BY cd.nombre;
  v_fila record;
  v_actual text;
  v_contador int := 0;
BEGIN
  OPEN cur_docs;
  LOOP
    FETCH cur_docs INTO v_fila;
    EXIT WHEN NOT FOUND;

    -- Si cambió la categoría, se entrega el total de la anterior
    IF v_actual IS NOT NULL AND v_actual <> v_fila.nom THEN
      categoria := v_actual;
      total := v_contador;
      RETURN NEXT;
      v_contador := 0;
    END IF;

    v_actual := v_fila.nom;
    v_contador := v_contador + 1;
  END LOOP;
  CLOSE cur_docs;

  -- Total de la última categoría
  IF v_actual IS NOT NULL THEN
    categoria := v_actual;
    total := v_contador;
    RETURN NEXT;
  END IF;
END;
$$;

-- PRUEBA C07
-- SELECT * FROM cur_documentos_por_categoria(
--   (SELECT id_periodo FROM documento WHERE NOT anulado LIMIT 1));

-- C08. cur_categorias_sin_documentos
CREATE OR REPLACE FUNCTION cur_categorias_sin_documentos(p_periodo int)
RETURNS TABLE(carrera text, categoria text)
LANGUAGE plpgsql
AS $$
DECLARE
  cur_pendientes CURSOR FOR
    SELECT ca.id_carrera, ca.nombre AS nom_carrera,
           cd.id_categoria, cd.nombre AS nom_categoria
    FROM carrera ca
    CROSS JOIN periodo_categoria pc
    JOIN categoria_documental cd USING (id_categoria)
    WHERE pc.id_periodo = p_periodo AND ca.activa
    ORDER BY ca.nombre, cd.nombre;
  v_fila record;
BEGIN
  OPEN cur_pendientes;
  LOOP
    FETCH cur_pendientes INTO v_fila;
    EXIT WHEN NOT FOUND;

    -- Si la carrera no tiene documentos en esa categoría, se muestra
    IF NOT EXISTS (SELECT 1 FROM documento d
                   WHERE d.id_periodo = p_periodo
                     AND d.id_carrera = v_fila.id_carrera
                     AND d.id_categoria = v_fila.id_categoria
                     AND NOT d.anulado) THEN
      carrera := v_fila.nom_carrera;
      categoria := v_fila.nom_categoria;
      RETURN NEXT;
    END IF;
  END LOOP;
  CLOSE cur_pendientes;
END;
$$;

-- PRUEBA C08
-- SELECT * FROM cur_categorias_sin_documentos(
--   (SELECT id_periodo FROM periodo WHERE estado = 'ACTIVO' LIMIT 1));

-- C09. cur_documentos_duplicados
CREATE OR REPLACE FUNCTION cur_documentos_duplicados()
RETURNS TABLE(id_documento int, archivo text, id_tutor int, id_periodo int)
LANGUAGE plpgsql
AS $$
DECLARE
  cur_docs CURSOR FOR
    SELECT d.id_documento AS id, d.nombre_archivo AS arch,
           d.id_usuario AS usu, d.id_periodo AS per
    FROM documento d
    WHERE NOT d.anulado
    ORDER BY d.id_usuario, d.id_periodo, LOWER(d.nombre_archivo), d.id_documento;
  v_fila record;
  v_anterior record;
  v_hay_anterior boolean := false;
BEGIN
  OPEN cur_docs;
  LOOP
    FETCH cur_docs INTO v_fila;
    EXIT WHEN NOT FOUND;

    -- Se compara cada documento con el anterior
    IF v_hay_anterior THEN
      IF v_fila.usu = v_anterior.usu
         AND v_fila.per = v_anterior.per
         AND LOWER(v_fila.arch) = LOWER(v_anterior.arch) THEN
        id_documento := v_fila.id;
        archivo := v_fila.arch;
        id_tutor := v_fila.usu;
        id_periodo := v_fila.per;
        RETURN NEXT;
      END IF;
    END IF;

    v_anterior := v_fila;
    v_hay_anterior := true;
  END LOOP;
  CLOSE cur_docs;
END;
$$;

-- PRUEBA C09
-- SELECT * FROM cur_documentos_duplicados();

-- C10. cur_reporte_por_tutor
CREATE OR REPLACE FUNCTION cur_reporte_por_tutor()
RETURNS TABLE(tutor text, total bigint, observacion text)
LANGUAGE plpgsql
AS $$
DECLARE
  cur_tutores CURSOR FOR
    SELECT u.id_usuario, u.nombres
    FROM usuario u
    JOIN rol r USING (id_rol)
    WHERE r.nombre = 'tutor'
    ORDER BY u.nombres;
  v_fila record;
BEGIN
  OPEN cur_tutores;
  LOOP
    FETCH cur_tutores INTO v_fila;
    EXIT WHEN NOT FOUND;

    tutor := v_fila.nombres;
    total := fn_total_documentos_tutor(v_fila.id_usuario);

    IF total = 0 THEN
      observacion := 'Sin documentos';
    ELSE
      observacion := 'Con documentos';
    END IF;

    RETURN NEXT;
  END LOOP;
  CLOSE cur_tutores;
END;
$$;

-- PRUEBA C10
-- SELECT * FROM cur_reporte_por_tutor();

