# Roles y privilegios de PostgreSQL

| Archivo | Para qué sirve | Quién lo ejecuta |
|---|---|---|
| `01_roles_privilegios.sql` | Crea los roles y las cuentas, revoca los permisos generales y concede los de la matriz | Dueño de la base |
| `02_pruebas_acceso.sql` | 40 pruebas de acceso permitido, denegado y revocado. Muestra una tabla y no deja cambios | Dueño de la base (superusuario) |
| `03_sesiones_por_usuario.sql` | Las mismas reglas, para probar conectado con cada cuenta | Cada cuenta de prueba |

La matriz, la justificación y las evidencias están en `docs/seguridad/informe_roles_privilegios.pdf`. Las salidas completas de las pruebas están en `evidencias/seguridad`.

## Roles

| Rol | Perfil | Cuenta |
|---|---|---|
| `rol_administrador` | Administrador general | `usr_admin_prueba` |
| `rol_coordinador` | Coordinador de carrera y de área (solo lectura) | `usr_coordinador_prueba` |
| `rol_tutor` | Tutor | `usr_tutor_prueba` |
| `rol_auditor` | Historial y reportes (solo lectura) | `usr_auditor_prueba` |
| `rol_aplicacion` | Conexión de la app | `usr_app` |

## Cómo ejecutarlo en la base local

Desde la raíz del repositorio, en PowerShell. Cambiar `USUARIO` por el dueño de la base y `postgres_abd` por el nombre del contenedor.

1. Copiar los scripts al contenedor: `docker cp sql postgres_abd:/tmp/`
2. Crear una base nueva para la prueba (no toca la que ya existe): `docker exec postgres_abd createdb -U USUARIO tutorias_seguridad`
3. Crear la estructura y los datos de demostración: `docker exec -w /tmp/sql postgres_abd psql -q -v ON_ERROR_STOP=1 -U USUARIO -d tutorias_seguridad -f base/00_base.sql -f base/rf01.sql -f base/rf02.sql -f base/rf03.sql -f base/rf04_tutorias.sql -f base/rf05_archivos_en_bd.sql -f elementos/00_auditoria.sql -f elementos/01_funciones.sql -f elementos/02_disparadores.sql -f elementos/03_cursores.sql -f elementos/04_vistas.sql -f elementos/05_procedimientos.sql -f base/rf06_presentaciones_enlaces.sql -f base/rf07_un_periodo_activo.sql -f base/usuario_contrasena.sql -f base/recuperacion_contrasena.sql -f datos/demo_software.sql`
4. Crear los roles: `docker exec postgres_abd psql -q -v ON_ERROR_STOP=1 -U USUARIO -d tutorias_seguridad -f /tmp/sql/seguridad/01_roles_privilegios.sql`
5. Ejecutar las pruebas: `docker exec postgres_abd psql -q -v ON_ERROR_STOP=1 -U USUARIO -d tutorias_seguridad -f /tmp/sql/seguridad/02_pruebas_acceso.sql`

También se pueden abrir y ejecutar en pgAdmin (`02` completo con F5). La columna `correcto` debe decir `SI` en las 40 filas.

## Contraseñas

Las cuentas se crean sin contraseña y así no pueden iniciar sesión. Se asigna con `\password usr_tutor_prueba` en psql, o en pgAdmin en Login/Group Roles > cuenta > Properties > Definition. **No se escriben en ningún archivo del repositorio.**

## Conectar la aplicación con `usr_app`

El código no cambia: solo el usuario y la contraseña de la cadena de conexión. En local se guarda con `dotnet user-secrets`. En Render se cambia la variable `ConnectionStrings__Postgres`; con el Session pooler de Supabase el usuario lleva la referencia del proyecto (`usr_app.REFERENCIA`). Primero se ejecuta `01` en Supabase y se asigna la contraseña; después se cambia la variable.

En Supabase, `02` no funciona porque el dueño no es superusuario. Allí se usa `03` con cada cuenta.

## Si se agregan tablas o funciones

Añadir sus permisos en `01_roles_privilegios.sql` y volver a ejecutarlo. Se puede repetir sin error.
