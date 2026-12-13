-- CURSORES C01 a C10 (Repositorio de Tutorias)
-- C01, C02, C03 (Roselyn) y C07, C08, C09, C10 (Mayummy): definicion tal como esta guardada en Supabase.
-- C04, C05, C06 (Kamila): tomados de 03_cursores_kamila.sql.
-- Solo se acomodaron los saltos de linea y la sangria para que se pueda leer; las palabras son las mismas.


-- C01: cur_categorias_por_periodo
CREATE OR REPLACE FUNCTION public.cur_categorias_por_periodo()
RETURNS TABLE(periodo_id integer, periodo_nombre character varying, total_categorias integer, acumulado integer)
LANGUAGE plpgsql
STABLE
AS $function$
DECLARE
    cur_periodos CURSOR FOR SELECT p.id_periodo, p.nombre FROM public.periodo p ORDER BY p.id_periodo;
    v_id integer;
    v_nombre varchar;
    v_total integer;
    v_acum integer := 0;
BEGIN
    OPEN cur_periodos;
    LOOP
        FETCH cur_periodos INTO v_id, v_nombre;
        EXIT WHEN NOT FOUND;
        v_total := public.fn_total_categorias_periodo(v_id);
        v_acum := v_acum + v_total;
        periodo_id := v_id;
        periodo_nombre := v_nombre;
        total_categorias := v_total;
        acumulado := v_acum;
        RETURN NEXT;
    END LOOP;
    CLOSE cur_periodos;
END;
$function$;


-- C02: cur_reutilizar_categorias
CREATE OR REPLACE FUNCTION public.cur_reutilizar_categorias(p_origen integer, p_destino integer)
RETURNS integer
LANGUAGE plpgsql
AS $function$
DECLARE
    cur_cat CURSOR (c_periodo integer) FOR
        SELECT pc.id_categoria
        FROM public.periodo_categoria pc
        JOIN public.categoria_documental c ON c.id_categoria = pc.id_categoria
        WHERE pc.id_periodo = c_periodo AND c.activa
        ORDER BY pc.id_categoria;
    v_cat integer;
    v_copiadas integer := 0;
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.periodo WHERE id_periodo = p_origen) THEN
        RAISE EXCEPTION 'El periodo origen % no existe', p_origen;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM public.periodo WHERE id_periodo = p_destino) THEN
        RAISE EXCEPTION 'El periodo destino % no existe', p_destino;
    END IF;
    IF p_origen = p_destino THEN
        RAISE EXCEPTION 'El periodo origen y destino no pueden ser el mismo';
    END IF;
    OPEN cur_cat(p_origen);
    LOOP
        FETCH cur_cat INTO v_cat;
        EXIT WHEN NOT FOUND;
        IF NOT EXISTS (SELECT 1 FROM public.periodo_categoria WHERE id_periodo = p_destino AND id_categoria = v_cat) THEN
            INSERT INTO public.periodo_categoria (id_periodo, id_categoria) VALUES (p_destino, v_cat);
            v_copiadas := v_copiadas + 1;
        END IF;
    END LOOP;
    CLOSE cur_cat;
    RETURN v_copiadas;
END;
$function$;


-- C03: cur_categorias_sin_uso
CREATE OR REPLACE FUNCTION public.cur_categorias_sin_uso()
RETURNS TABLE(categoria_id integer, categoria_nombre character varying)
LANGUAGE plpgsql
STABLE
AS $function$
DECLARE
    cur_categorias CURSOR FOR SELECT c.id_categoria, c.nombre FROM public.categoria_documental c ORDER BY c.id_categoria;
    v_id integer;
    v_nombre varchar;
BEGIN
    OPEN cur_categorias;
    LOOP
        FETCH cur_categorias INTO v_id, v_nombre;
        EXIT WHEN NOT FOUND;
        IF NOT EXISTS (SELECT 1 FROM public.periodo_categoria pc WHERE pc.id_categoria = v_id) THEN
            categoria_id := v_id;
            categoria_nombre := v_nombre;
            RETURN NEXT;
        END IF;
    END LOOP;
    CLOSE cur_categorias;
END;
$function$;


-- C04: cur_usuarios_por_rol
CREATE OR REPLACE FUNCTION cur_usuarios_por_rol()
RETURNS TABLE(rol_nombre text, total_usuarios integer, acumulado integer)
LANGUAGE plpgsql
AS $$
DECLARE
    cur CURSOR FOR SELECT id_rol, nombre FROM rol ORDER BY id_rol;
    fila RECORD;
    v_total integer;
    v_suma integer := 0;
BEGIN
    OPEN cur;
    FETCH cur INTO fila;
    WHILE FOUND LOOP
        SELECT COUNT(*) INTO v_total FROM usuario WHERE id_rol = fila.id_rol;
        v_suma := v_suma + v_total;

        rol_nombre := fila.nombre;
        total_usuarios := v_total;
        acumulado := v_suma;
        RETURN NEXT;

        FETCH cur INTO fila;
    END LOOP;
    CLOSE cur;
END;
$$;



-- C05: cur_usuarios_por_carrera
CREATE OR REPLACE FUNCTION cur_usuarios_por_carrera()
RETURNS TABLE(facultad_nombre text, carrera_nombre text, total_usuarios integer, acumulado integer)
LANGUAGE plpgsql
AS $$
DECLARE
    cur CURSOR FOR
        SELECT c.id_carrera, c.nombre AS carrera, f.nombre AS facultad
        FROM carrera c
        INNER JOIN facultad f ON f.id_facultad = c.id_facultad
        ORDER BY f.nombre, c.nombre;
    fila RECORD;
    v_total integer;
    v_suma integer := 0;
BEGIN
    OPEN cur;
    FETCH cur INTO fila;
    WHILE FOUND LOOP
        SELECT COUNT(*) INTO v_total FROM usuario WHERE id_carrera = fila.id_carrera;
        v_suma := v_suma + v_total;

        facultad_nombre := fila.facultad;
        carrera_nombre := fila.carrera;
        total_usuarios := v_total;
        acumulado := v_suma;
        RETURN NEXT;

        FETCH cur INTO fila;
    END LOOP;
    CLOSE cur;
END;
$$;



-- C06: cur_usuarios_sin_carrera
CREATE OR REPLACE FUNCTION cur_usuarios_sin_carrera()
RETURNS TABLE(usuario_id integer, usuario_nombres text, usuario_rol text)
LANGUAGE plpgsql
AS $$
DECLARE
    cur CURSOR FOR
        SELECT u.id_usuario, u.nombres, r.nombre AS rol, u.id_carrera
        FROM usuario u
        INNER JOIN rol r ON r.id_rol = u.id_rol
        ORDER BY u.id_usuario;
    fila RECORD;
BEGIN
    OPEN cur;
    FETCH cur INTO fila;
    WHILE FOUND LOOP
        IF fila.id_carrera IS NULL AND fila.rol IN ('coordinador de carrera', 'tutor') THEN
            usuario_id := fila.id_usuario;
            usuario_nombres := fila.nombres;
            usuario_rol := fila.rol;
            RETURN NEXT;
        END IF;
        FETCH cur INTO fila;
    END LOOP;
    CLOSE cur;
END;
$$;



-- C07: cur_documentos_por_categoria
CREATE OR REPLACE FUNCTION public.cur_documentos_por_categoria(p_periodo integer)
RETURNS TABLE(categoria text, total integer)
LANGUAGE plpgsql
AS $function$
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
$function$;


-- C08: cur_categorias_sin_documentos
CREATE OR REPLACE FUNCTION public.cur_categorias_sin_documentos(p_periodo integer)
RETURNS TABLE(carrera text, categoria text)
LANGUAGE plpgsql
AS $function$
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
$function$;


-- C09: cur_documentos_duplicados
CREATE OR REPLACE FUNCTION public.cur_documentos_duplicados()
RETURNS TABLE(id_documento integer, archivo text, id_tutor integer, id_periodo integer)
LANGUAGE plpgsql
AS $function$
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
$function$;


-- C10: cur_reporte_por_tutor
CREATE OR REPLACE FUNCTION public.cur_reporte_por_tutor()
RETURNS TABLE(tutor text, total bigint, observacion text)
LANGUAGE plpgsql
AS $function$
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
$function$;
