-- 01_funciones.sql
-- 10 funciones definidas por el usuario - Repositorio de Tutorías
-- Grupo 07 - Administración de Bases de Datos (UTEQ)

-- F01: devuelve el id del periodo activo hoy
CREATE OR REPLACE FUNCTION public.fn_periodo_activo()
RETURNS integer
LANGUAGE sql
STABLE
AS $function$
    SELECT id_periodo
    FROM periodo
    WHERE estado = 'ACTIVO'
      AND CURRENT_DATE BETWEEN fecha_inicio AND fecha_fin
    ORDER BY fecha_inicio DESC
    LIMIT 1;
$function$;

-- F02: cuenta las categorías de un periodo
CREATE OR REPLACE FUNCTION public.fn_total_categorias_periodo(p_periodo integer)
RETURNS integer
LANGUAGE sql
STABLE
AS $function$
    SELECT COUNT(*)::INTEGER
    FROM periodo_categoria
    WHERE id_periodo = p_periodo;
$function$;

-- F03: indica si ya existe una categoría con ese nombre
CREATE OR REPLACE FUNCTION public.fn_existe_categoria(p_nombre text)
RETURNS boolean
LANGUAGE sql
STABLE
AS $function$
    SELECT EXISTS (
        SELECT 1
        FROM categoria_documental
        WHERE lower(trim(nombre)) = lower(trim(p_nombre))
    );
$function$;

-- F04: devuelve el estado del periodo: Activo, Futuro o Cerrado
CREATE OR REPLACE FUNCTION public.fn_estado_periodo(p_periodo integer)
RETURNS text
LANGUAGE plpgsql
STABLE
AS $function$
DECLARE
    v_estado VARCHAR(10);
    v_inicio DATE;
    v_fin    DATE;
BEGIN
    SELECT estado, fecha_inicio, fecha_fin
      INTO v_estado, v_inicio, v_fin
    FROM periodo
    WHERE id_periodo = p_periodo;

    IF NOT FOUND THEN
        RETURN 'No existe';
    ELSIF v_estado = 'CERRADO' OR CURRENT_DATE > v_fin THEN
        RETURN 'Cerrado';
    ELSIF CURRENT_DATE < v_inicio THEN
        RETURN 'Futuro';
    ELSE
        RETURN 'Activo';
    END IF;
END;
$function$;

-- F05: devuelve el nombre del usuario junto con su rol
CREATE OR REPLACE FUNCTION public.fn_nombre_completo_usuario(p_usuario integer)
RETURNS text
LANGUAGE sql
AS $function$
    SELECT CONCAT(u.nombres, ' - ', r.nombre)
    FROM usuario u
    INNER JOIN rol r ON r.id_rol = u.id_rol
    WHERE u.id_usuario = p_usuario;
$function$;

-- F06: cuenta las carreras de una facultad
CREATE OR REPLACE FUNCTION public.fn_contar_carreras_facultad(p_facultad integer)
RETURNS bigint
LANGUAGE sql
AS $function$
    SELECT COUNT(*)
    FROM carrera
    WHERE id_facultad = p_facultad;
$function$;

-- F07: valida que el correo tenga un formato básico
CREATE OR REPLACE FUNCTION public.fn_validar_correo(p_correo text)
RETURNS boolean
LANGUAGE sql
AS $function$
    SELECT p_correo LIKE '%@%.%'
       AND p_correo NOT LIKE '% %';
$function$;

-- F08: cuenta los documentos de un tutor que no están anulados
CREATE OR REPLACE FUNCTION public.fn_total_documentos_tutor(p_usuario integer)
RETURNS bigint
LANGUAGE plpgsql
STABLE
AS $function$
DECLARE
  v_total bigint;
BEGIN
  -- Cuenta los documentos del tutor que no están anulados
  SELECT count(*) INTO v_total
  FROM documento
  WHERE id_usuario = p_usuario AND NOT anulado;

  RETURN v_total;
END;
$function$;

-- F09: valida que el archivo sea PDF o DOCX
CREATE OR REPLACE FUNCTION public.fn_validar_extension(p_archivo text)
RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE
AS $function$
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
$function$;

-- F10: porcentaje de categorías del periodo con documentos en la carrera
CREATE OR REPLACE FUNCTION public.fn_porcentaje_cumplimiento(p_periodo integer, p_carrera integer)
RETURNS numeric
LANGUAGE plpgsql
STABLE
AS $function$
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
$function$;
