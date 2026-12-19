/* rf07_un_periodo_activo.sql: solo puede haber UN periodo ACTIVO; los demás quedan CERRADOS.
   Corrección del ingeniero (18-dic). Requiere rf01.sql (tabla periodo). Se puede ejecutar más de una vez. */

-- 1) Si hoy hay varios periodos activos, se deja activo solo el más reciente
UPDATE periodo SET estado = 'CERRADO'
WHERE estado = 'ACTIVO'
  AND id_periodo <> (SELECT id_periodo FROM periodo WHERE estado = 'ACTIVO'
                     ORDER BY fecha_inicio DESC, id_periodo DESC LIMIT 1);

-- 2) Regla en la BD: índice único parcial (no puede existir un segundo periodo ACTIVO)
CREATE UNIQUE INDEX IF NOT EXISTS ux_periodo_un_activo ON periodo ((estado)) WHERE estado = 'ACTIVO';

-- 3) Disparador con un mensaje claro (antes de que salte el índice).
--    Se llama trg_validar_un_... para que corra DESPUÉS de trg_validar_fechas_periodo (T01):
--    PostgreSQL ejecuta los disparadores en orden alfabético.
CREATE OR REPLACE FUNCTION public.trgfn_un_periodo_activo()
RETURNS trigger
LANGUAGE plpgsql
AS $function$
DECLARE
    v_otro varchar;
BEGIN
    IF NEW.estado = 'ACTIVO' THEN
        SELECT nombre INTO v_otro FROM periodo
        WHERE estado = 'ACTIVO' AND id_periodo <> NEW.id_periodo
        LIMIT 1;
        IF v_otro IS NOT NULL THEN
            RAISE EXCEPTION 'Ya hay un periodo activo (%). Ciérralo antes de activar otro.', v_otro;
        END IF;
    END IF;
    RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS trg_validar_un_periodo_activo ON public.periodo;
CREATE TRIGGER trg_validar_un_periodo_activo
BEFORE INSERT OR UPDATE OF estado ON public.periodo
FOR EACH ROW EXECUTE FUNCTION trgfn_un_periodo_activo();
