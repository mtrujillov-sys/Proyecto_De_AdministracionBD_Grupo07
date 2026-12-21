-- preparar_demo_roselyn.sql
-- Ejecutar UNA vez antes de la exposición (pegar todo y Run).
-- 1) Borra lo que quedó de las pruebas, 2) vuelve a instalar T01, P01 y P03 tal como están en GitHub,
-- 3) al final muestra qué elementos hay y qué periodos quedan.

DELETE FROM periodo_categoria WHERE id_periodo IN (SELECT id_periodo FROM periodo WHERE nombre IN ('Demo 2030-1', 'Periodo con fechas malas'));
DELETE FROM periodo WHERE nombre IN ('Demo 2030-1', 'Periodo con fechas malas');

-- T01: valida las fechas del periodo (BEFORE INSERT/UPDATE en periodo)
CREATE OR REPLACE FUNCTION public.trgfn_validar_fechas_periodo()
RETURNS trigger
LANGUAGE plpgsql
AS $function$
BEGIN
    IF NEW.fecha_inicio IS NULL OR NEW.fecha_fin IS NULL THEN
        RAISE EXCEPTION 'El periodo debe tener fecha de inicio y fecha de fin';
    END IF;
    IF NEW.fecha_fin <= NEW.fecha_inicio THEN
        RAISE EXCEPTION 'La fecha fin (%) debe ser mayor que la fecha inicio (%)', NEW.fecha_fin, NEW.fecha_inicio;
    END IF;
    RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_validar_fechas_periodo ON public.periodo;
CREATE TRIGGER trg_validar_fechas_periodo
BEFORE INSERT OR UPDATE ON public.periodo
FOR EACH ROW EXECUTE FUNCTION trgfn_validar_fechas_periodo();

CREATE OR REPLACE PROCEDURE public.sp_crear_periodo(IN p_nombre character varying, IN p_inicio date, IN p_fin date)
 LANGUAGE plpgsql
AS $procedure$
DECLARE
    v_id integer;
    v_estado varchar := 'ACTIVO';
BEGIN
    IF p_nombre IS NULL OR btrim(p_nombre) = '' THEN
        RAISE EXCEPTION 'El nombre del periodo es obligatorio';
    END IF;
    IF p_inicio IS NULL OR p_fin IS NULL OR p_fin <= p_inicio THEN
        RAISE EXCEPTION 'Las fechas son obligatorias y la fecha fin debe ser mayor que la fecha inicio';
    END IF;
    IF EXISTS (SELECT 1 FROM public.periodo WHERE lower(nombre) = lower(btrim(p_nombre))) THEN
        RAISE EXCEPTION 'Ya existe un periodo con el nombre %', p_nombre;
    END IF;
    IF EXISTS (SELECT 1 FROM public.periodo WHERE p_inicio <= fecha_fin AND p_fin >= fecha_inicio) THEN
        RAISE EXCEPTION 'Las fechas % a % se cruzan con otro periodo existente', p_inicio, p_fin;
    END IF;

    IF EXISTS (SELECT 1 FROM public.periodo WHERE estado = 'ACTIVO') THEN
        v_estado := 'CERRADO';
    END IF;

    INSERT INTO public.periodo (nombre, fecha_inicio, fecha_fin, estado)
    VALUES (btrim(p_nombre), p_inicio, p_fin, v_estado)
    RETURNING id_periodo INTO v_id;

    RAISE NOTICE 'Periodo % creado con id % (estado %)', p_nombre, v_id, v_estado;
END;
$procedure$;

CREATE OR REPLACE PROCEDURE public.sp_reutilizar_categorias(IN p_origen integer, IN p_destino integer)
 LANGUAGE plpgsql
AS $procedure$
DECLARE
    v_copiadas integer;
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
    -- Un periodo cerrado que todavía no empieza se puede preparar (copiarle carpetas);
    -- como solo puede haber un periodo ACTIVO, el siguiente semestre se crea cerrado.
    IF EXISTS (SELECT 1 FROM public.periodo WHERE id_periodo = p_destino AND estado = 'CERRADO'
               AND fecha_inicio <= CURRENT_DATE) THEN
        RAISE EXCEPTION 'El periodo destino % esta cerrado', p_destino;
    END IF;

    INSERT INTO public.periodo_categoria (id_periodo, id_categoria)
    SELECT p_destino, pc.id_categoria
    FROM public.periodo_categoria pc
    JOIN public.categoria_documental c ON c.id_categoria = pc.id_categoria
    WHERE pc.id_periodo = p_origen AND c.activa
    ON CONFLICT DO NOTHING;
    GET DIAGNOSTICS v_copiadas = ROW_COUNT;

    RAISE NOTICE 'Categorias copiadas del periodo % al %: %', p_origen, p_destino, v_copiadas;
END;
$procedure$;

SELECT 'T01 trg_validar_fechas_periodo' AS elemento,
       EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'trg_validar_fechas_periodo') AS instalado
UNION ALL SELECT 'P01 sp_crear_periodo', EXISTS (SELECT 1 FROM pg_proc WHERE proname = 'sp_crear_periodo')
UNION ALL SELECT 'P03 sp_reutilizar_categorias', EXISTS (SELECT 1 FROM pg_proc WHERE proname = 'sp_reutilizar_categorias')
UNION ALL SELECT 'V02 vw_categorias_por_periodo', EXISTS (SELECT 1 FROM pg_views WHERE viewname = 'vw_categorias_por_periodo')
UNION ALL SELECT 'Quedan periodos de prueba', EXISTS (SELECT 1 FROM periodo WHERE nombre IN ('Demo 2030-1', 'Periodo con fechas malas'));
-- Debe salir true en los 4 elementos y false en "Quedan periodos de prueba".
