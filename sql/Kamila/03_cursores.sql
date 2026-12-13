-- CURSORES DE KAMILA (C04, C05, C06)
-- Son cursores explicitos (DECLARE, OPEN, FETCH, CLOSE) dentro de una funcion.
-- Cada funcion devuelve una tabla con una fila por cada vuelta del cursor.


-- C04: cur_usuarios_por_rol
-- Descripcion: recorre los roles, cuenta los usuarios de cada uno y acumula un total general.
-- Aplicacion: resumen de cuantos usuarios tiene cada rol del repositorio.
-- Por que un cursor: hay que tomar cada rol fila por fila, contar sus usuarios
-- y sumarlos a un total que se va acumulando.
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

-- Prueba C04
SELECT * FROM cur_usuarios_por_rol();


-- C05: cur_usuarios_por_carrera
-- Descripcion: recorre las carreras de cada facultad, cuenta los usuarios de cada una y acumula el total.
-- Aplicacion: saber cuantos usuarios tiene cada carrera.
-- Por que un cursor: se visita cada carrera con su facultad, una por una,
-- se cuentan sus usuarios y se acumula el total general.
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

-- Prueba C05
SELECT * FROM cur_usuarios_por_carrera();


-- C06: cur_usuarios_sin_carrera
-- Descripcion: recorre los usuarios y encuentra los que no tienen carrera
-- pero la necesitan por su rol (coordinador de carrera y tutor).
-- Aplicacion: revisar los datos para que el administrador complete las carreras que faltan.
-- Por que un cursor: se revisa usuario por usuario si su rol necesita carrera
-- y si esta vacia, y solo entonces se agrega a la lista.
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

-- Prueba C06
SELECT * FROM cur_usuarios_sin_carrera();
