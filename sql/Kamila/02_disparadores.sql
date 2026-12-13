-- DISPARADORES DE KAMILA (T04, T05, T06, T07)
-- Necesita las funciones fn_validar_correo y fn_contar_carreras_facultad (archivo 01).
-- Las funciones de los triggers empiezan con trgfn_ y no cuentan como las 10 funciones.

-- Tabla de auditoria que usa T06
CREATE TABLE IF NOT EXISTS auditoria_usuario (
    id_auditoria serial PRIMARY KEY,
    accion text NOT NULL,
    id_usuario integer,
    nombres_anterior text,
    nombres_nuevo text,
    correo_anterior text,
    correo_nuevo text,
    rol_anterior integer,
    rol_nuevo integer,
    fecha timestamp NOT NULL DEFAULT now()
);


-- T04: trg_validar_correo_usuario
-- Tabla: usuario. Evento: INSERT y UPDATE. Momento: BEFORE.
-- Descripcion: revisa el correo antes de guardar al usuario.
-- Aplicacion: no deja registrar usuarios con el correo mal escrito.
-- Resultado esperado: si el correo es invalido da error y no guarda.
CREATE OR REPLACE FUNCTION trgfn_validar_correo_usuario()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NOT fn_validar_correo(NEW.correo) THEN
        RAISE EXCEPTION 'El correo no es valido';
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_validar_correo_usuario
BEFORE INSERT OR UPDATE ON usuario
FOR EACH ROW
EXECUTE FUNCTION trgfn_validar_correo_usuario();

-- Prueba T04 (debe dar error)
INSERT INTO usuario (nombres, correo, id_rol, id_carrera)
VALUES ('Prueba T04', 'correo-malo', 4, 1);

-- Prueba T04 con un correo valido (debe pasar)
INSERT INTO usuario (nombres, correo, id_rol, id_carrera)
VALUES ('Prueba T04 valido', 'prueba.t04@prueba.edu.ec', 4, 1);

SELECT id_usuario, nombres, correo, id_rol, id_carrera
FROM usuario
WHERE correo = 'prueba.t04@prueba.edu.ec';


-- T05: trg_bloquear_eliminar_facultad
-- Tabla: facultad. Evento: DELETE. Momento: BEFORE.
-- Descripcion: revisa si la facultad todavia tiene carreras.
-- Aplicacion: evita borrar una facultad y dejar carreras sin facultad.
-- Resultado esperado: si tiene carreras da error y no borra.
CREATE OR REPLACE FUNCTION trgfn_bloquear_eliminar_facultad()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF fn_contar_carreras_facultad(OLD.id_facultad) > 0 THEN
        RAISE EXCEPTION 'No se puede eliminar la facultad porque tiene carreras';
    END IF;
    RETURN OLD;
END;
$$;

CREATE TRIGGER trg_bloquear_eliminar_facultad
BEFORE DELETE ON facultad
FOR EACH ROW
EXECUTE FUNCTION trgfn_bloquear_eliminar_facultad();

-- Prueba T05 (debe dar error, la facultad 1 tiene carreras)
DELETE FROM facultad WHERE id_facultad = 1;

-- Prueba T05 con una facultad sin carreras (debe dejar borrar)
INSERT INTO facultad (nombre) VALUES ('Facultad Sin Carreras KC');

DELETE FROM facultad WHERE nombre = 'Facultad Sin Carreras KC';

SELECT COUNT(*) AS facultades_encontradas
FROM facultad
WHERE nombre = 'Facultad Sin Carreras KC';


-- T06: trg_auditoria_usuario
-- Tabla: usuario. Evento: INSERT, UPDATE y DELETE. Momento: AFTER.
-- Descripcion: guarda en auditoria_usuario que se hizo, el dato anterior, el nuevo y la fecha.
-- Aplicacion: lleva el historial de cambios de los usuarios.
-- Resultado esperado: una fila nueva en auditoria_usuario por cada cambio.
CREATE OR REPLACE FUNCTION trgfn_auditoria_usuario()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO auditoria_usuario (accion, id_usuario, nombres_nuevo, correo_nuevo, rol_nuevo)
        VALUES ('INSERT', NEW.id_usuario, NEW.nombres, NEW.correo, NEW.id_rol);
    ELSIF TG_OP = 'UPDATE' THEN
        INSERT INTO auditoria_usuario (accion, id_usuario, nombres_anterior, nombres_nuevo,
                                       correo_anterior, correo_nuevo, rol_anterior, rol_nuevo)
        VALUES ('UPDATE', NEW.id_usuario, OLD.nombres, NEW.nombres,
                OLD.correo, NEW.correo, OLD.id_rol, NEW.id_rol);
    ELSIF TG_OP = 'DELETE' THEN
        INSERT INTO auditoria_usuario (accion, id_usuario, nombres_anterior, correo_anterior, rol_anterior)
        VALUES ('DELETE', OLD.id_usuario, OLD.nombres, OLD.correo, OLD.id_rol);
    END IF;
    RETURN NULL;
END;
$$;

CREATE TRIGGER trg_auditoria_usuario
AFTER INSERT OR UPDATE OR DELETE ON usuario
FOR EACH ROW
EXECUTE FUNCTION trgfn_auditoria_usuario();

-- Prueba T06: se crea un usuario de prueba, se modifica y se borra
-- Antes
SELECT id_auditoria, accion, nombres_anterior, nombres_nuevo, fecha
FROM auditoria_usuario
ORDER BY id_auditoria;

INSERT INTO usuario (nombres, correo, id_rol, id_carrera)
VALUES ('Usuario Auditoria KC', 'auditoria.kc@prueba.edu.ec', 4, 1);

UPDATE usuario SET nombres = 'Usuario Auditoria KC editado'
WHERE correo = 'auditoria.kc@prueba.edu.ec';

DELETE FROM usuario WHERE correo = 'auditoria.kc@prueba.edu.ec';

-- Despues
SELECT id_auditoria, accion, nombres_anterior, nombres_nuevo, fecha
FROM auditoria_usuario
ORDER BY id_auditoria;


-- T07: trg_coordinador_unico_carrera
-- Tabla: usuario. Evento: INSERT y UPDATE. Momento: BEFORE.
-- Descripcion: revisa que una carrera no tenga dos coordinadores de carrera.
-- Aplicacion: cada carrera tiene un solo coordinador responsable.
-- Resultado esperado: si la carrera ya tiene coordinador da error y no guarda.
CREATE OR REPLACE FUNCTION trgfn_coordinador_unico_carrera()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_rol_coordinador integer;
BEGIN
    SELECT id_rol INTO v_rol_coordinador
    FROM rol
    WHERE nombre = 'coordinador de carrera';

    IF NEW.id_rol = v_rol_coordinador AND NEW.id_carrera IS NOT NULL THEN
        IF EXISTS (SELECT 1
                   FROM usuario
                   WHERE id_rol = v_rol_coordinador
                   AND id_carrera = NEW.id_carrera
                   AND id_usuario <> COALESCE(NEW.id_usuario, 0)) THEN
            RAISE EXCEPTION 'Esta carrera ya tiene un coordinador de carrera';
        END IF;
    END IF;
    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_coordinador_unico_carrera
BEFORE INSERT OR UPDATE ON usuario
FOR EACH ROW
EXECUTE FUNCTION trgfn_coordinador_unico_carrera();

-- Prueba T07 (debe dar error, la carrera 1 ya tiene coordinador de carrera)
INSERT INTO usuario (nombres, correo, id_rol, id_carrera)
VALUES ('Coordinador repetido KC', 'coord.repetido.kc@prueba.edu.ec', 2, 1);

-- Prueba T07 con una carrera sin coordinador (debe pasar)
INSERT INTO usuario (nombres, correo, id_rol, id_carrera)
VALUES ('Coordinador valido KC', 'coord.valido.kc@prueba.edu.ec', 2, 5);

SELECT id_usuario, nombres, correo, id_rol, id_carrera
FROM usuario
WHERE correo = 'coord.valido.kc@prueba.edu.ec';
