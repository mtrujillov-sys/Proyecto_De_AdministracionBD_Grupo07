# Repositorio de Tutorias

Aplicacion web para guardar y clasificar los documentos de tutorias por periodo (semestre), para cualquier facultad y carrera.

Proyecto de la materia Administracion de Bases de Datos (UTEQ, 5to nivel, Ingenieria de Software). Grupo 07.

## Integrantes

- Roselyn Sanchez: diseno base (tema claro y oscuro, tipografia, pestanas por rol), carpetas por periodo, activar o desactivar carpetas y carpeta Formatos. Antes: RF-01 periodos y categorias.
- Kamila Calle: login con Google (@uteq.edu.ec), sesion con rol, asignacion de tutores a carrera, semestre y paralelo, y vista de seguimiento. Antes: RF-02 facultades, carreras y usuarios.
- Mayummy Trujillo: pantalla del tutor (selector de tutoria, subida de Word, PDF, PowerPoint y enlaces, carpetas en verde o rojo), seguridad de documentos y README. Antes: RF-03 documentos.

## Tecnologias

- C# con ASP.NET Core MVC (.NET 11)
- Inicio de sesion con Google, solo para correos @uteq.edu.ec (validado en el servidor), y con correo y contrasena como respaldo
- Autenticacion por cookies y permisos por rol (administrador, coordinador y tutor)
- Npgsql (conector de PostgreSQL) con consultas parametrizadas
- PostgreSQL con la extension pgcrypto (local con Docker, en linea con Supabase)
- Archivos guardados dentro de la base de datos (tabla `documento_contenido`), no en OneDrive ni Google Drive
- Despliegue en Render con Docker
- Git y GitHub
## Requisitos previos

- .NET SDK 11
- Docker Desktop (o un PostgreSQL instalado)
- Git

## Como ejecutar el proyecto desde cero

Los comandos son para PowerShell, una linea cada uno. Cambiar `USUARIO` y `CLAVE` por los propios.

### Paso 1. Clonar el repositorio

```powershell
git clone https://github.com/mtrujillov-sys/Proyecto_De_AdministracionBD_Grupo07.git
cd Proyecto_De_AdministracionBD_Grupo07
```

### Paso 2. Iniciar PostgreSQL con Docker

```powershell
docker run --name postgres_abd -e POSTGRES_USER=USUARIO -e POSTGRES_PASSWORD=CLAVE -p 5432:5432 -d postgres:16
```

Si el contenedor ya existe, solo se inicia con:

```powershell
docker start postgres_abd
```

### Paso 3. Crear la base de datos

El nombre lleva mayuscula:

```powershell
docker exec -it postgres_abd createdb -U USUARIO repositorioTutorias
```

### Paso 4. Ejecutar los scripts SQL en este orden

Orden obligatorio (dependencias entre tablas y modulos):

```powershell
# Base y RF (tablas)
Get-Content sql\base\00_base.sql -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias
Get-Content sql\base\rf01.sql   -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias
Get-Content sql\base\rf02.sql   -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias
Get-Content sql\base\rf03.sql   -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias
Get-Content sql\base\rf04_tutorias.sql -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias
Get-Content sql\base\rf05_archivos_en_bd.sql -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias
Get-Content sql\base\rf06_presentaciones_enlaces.sql -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias
Get-Content sql\base\rf07_un_periodo_activo.sql -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias

# Datos masivos (incluye los usuarios MASIVO de prueba). Van ANTES de los disparadores
Get-Content sql\datos\datos_masivos.sql -Raw | docker exec -i postgres_abd psql -v ON_ERROR_STOP=1 -U USUARIO -d repositorioTutorias

# Elementos programables (funciones, disparadores, cursores, vistas, procedimientos)
Get-Content sql\elementos\00_auditoria.sql      -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias
Get-Content sql\elementos\01_funciones.sql      -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias
Get-Content sql\elementos\02_disparadores.sql   -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias
Get-Content sql\elementos\03_cursores.sql       -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias
Get-Content sql\elementos\04_vistas.sql         -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias
Get-Content sql\elementos\05_procedimientos.sql -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias

# Contrasenas del inicio de sesion (ejecutar DESPUES de los datos masivos)
Get-Content sql\base\usuario_contrasena.sql -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias

# Recuperar contrasena por correo
Get-Content sql\base\recuperacion_contrasena.sql -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias

# Datos de la demostracion de Software (ejecutar al final, despues de usuario_contrasena.sql)
Get-Content sql\datos\demo_software.sql -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias

# Roles y privilegios de PostgreSQL (siempre al final)
Get-Content sql\seguridad\01_roles_privilegios.sql -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias
```
Notas:
- Los datos masivos se cargan antes de los elementos programables, porque el disparador T09 impide insertar documentos en periodos cerrados.
- `rf03.sql` depende de tablas creadas en `rf01.sql` y `rf02.sql`.
- `rf03b_documentos.sql` no se ejecuta: lo mismo ya viene dentro de `rf04_tutorias.sql`.
- `rf04_tutorias.sql` crea las tablas de las pantallas del prototipo (asignaciones de tutoría, carpetas activables y formatos). Se puede ejecutar varias veces.
- `rf05_archivos_en_bd.sql` guarda el contenido de documentos y formatos dentro de la base (tabla `documento_contenido` y columna `formato.contenido`), para que no se pierdan cuando Render vuelve a desplegar. También crea la vista `vw_entregas_carpeta`. Va después de rf04 y se puede ejecutar varias veces.
- `rf06_presentaciones_enlaces.sql` permite subir PowerPoint (PPTX/PPT) y enlaces (por ejemplo Genially) en documentos y formatos: columna `url_enlace`, nuevos CHECK de tipo y tamaño, y actualiza F09 (`fn_validar_extension`) y T08 (`trg_validar_documento`). Se puede ejecutar varias veces.
- `rf07_un_periodo_activo.sql` deja **un solo periodo ACTIVO** (los demás quedan CERRADOS): cierra los activos que sobren, crea el índice único parcial `ux_periodo_un_activo` y el disparador `trg_validar_un_periodo_activo` con un mensaje claro. La app, al activar un periodo, cierra el anterior. Se puede ejecutar varias veces.
- `05_procedimientos.sql` depende de funciones, vistas y tablas de los scripts anteriores.
- `usuario_contrasena.sql` agrega la columna `contrasena_hash` y asigna la contrasena de prueba a los usuarios que no tienen una. Se puede ejecutar varias veces sin error. Si se cargan usuarios nuevos despues, volver a ejecutarlo.
- `demo_software.sql` deja lista la demostracion de la carrera de Software: un periodo activo, las carpetas activadas, los usuarios `admin`, `coord.software` y `tutor1` a `tutor3` (se ingresa con el correo completo, por ejemplo `admin@prueba.edu.ec`, y la contrasena `Cambiar123`), cada tutor con su curso asignado, 2 formatos en Word y algunos documentos ya entregados. Va al final, porque necesita las tablas, los elementos programables y `usuario_contrasena.sql`. Se puede ejecutar varias veces.
- Los datos masivos son opcionales para probar rendimiento (200 000 documentos), pero el usuario de prueba del inicio de sesion sale de ahi.

### Paso 5. Guardar la cadena de conexion

La clave no se sube a GitHub:

```powershell
dotnet user-secrets set "ConnectionStrings:Postgres" "Host=localhost;Port=5432;Database=repositorioTutorias;Username=USUARIO;Password=CLAVE" --project app
```
Opcional: para que "Recuperar contrasena" envie el correo (el resto de la app funciona sin esto):

```powershell
dotnet user-secrets set "Smtp:Host" "smtp.gmail.com" --project app
dotnet user-secrets set "Smtp:Puerto" "587" --project app
dotnet user-secrets set "Smtp:Usuario" "CORREO_DEL_PROYECTO" --project app
dotnet user-secrets set "Smtp:Clave" "CONTRASENA_DE_APLICACION" --project app
```

El enlace usa localhost, por lo que se abre en el mismo equipo donde corre la app.

### Paso 6. Ejecutar la aplicacion

```powershell
cd app
dotnet run
```

### Paso 7. Abrir el navegador

Abrir la direccion que muestra la consola (por defecto http://localhost:5093). La aplicacion siempre empieza en la pantalla de inicio de sesion.

## Iniciar sesion

Usuario de prueba:

- Correo: `masivo.tutor1@prueba.edu.ec`
- Contrasena: `Cambiar123`

Como funciona:

- La contrasena se guarda cifrada (pgcrypto, bcrypt) en `usuario.contrasena_hash` y se compara en la consulta con `crypt(@contrasena, contrasena_hash)`.
- Al iniciar sesion se crea una cookie. Marcar "Recordarme" la mantiene aunque se cierre el navegador.
- Todas las paginas exigen sesion por defecto. Solo `CuentaController` (login y salir) es publico.
- Si se abre una pagina sin sesion, la aplicacion redirige al login.

### Ingresar con Google (@uteq.edu.ec)

- El boton "Ingresar con correo @uteq.edu.ec" aparece solo si existen las variables `Google__ClientId` y `Google__ClientSecret`. Sin ellas se muestra "Proximamente" y el login con contrasena sigue igual.
- Solo se aceptan correos del dominio `uteq.edu.ec` (se puede cambiar con `Google__Dominio`).
- El correo debe existir en la tabla `usuario`: el rol y la carrera salen de la base, no de Google. Si no existe, el login muestra que pida al administrador crear su usuario.
- En Google Cloud la URI de redireccion autorizada es `https://proyecto-de-administracionbd-grupo07.onrender.com/signin-google`. Es gratis: solo usa los permisos basicos (correo y nombre).

## Aplicacion en linea (Render y Supabase)

La aplicacion esta desplegada y se abre solo con el enlace, sin Docker ni Visual Studio Code.

- Enlace: https://proyecto-de-administracionbd-grupo07.onrender.com/
- Servidor: Render (Docker, plan gratuito). Base de datos: Supabase (PostgreSQL).
- El plan gratuito se duerme tras unos 15 minutos sin uso: la primera carga puede tardar cerca de un minuto.
- Contrasena de todos los usuarios de prueba: `Cambiar123`

| Rol | Correo |
|---|---|
| Administrador general | admin@prueba.edu.ec |
| Coordinador de carrera | coord.software@prueba.edu.ec |
| Coordinador de area | area1@prueba.edu.ec |
| Tutor | tutor1@prueba.edu.ec |

Otros usuarios de prueba: coord.industrial, coord.admin y tutor2 a tutor6 (todos con @prueba.edu.ec).

En una instalacion local desde cero, `demo_software.sql` crea solo `admin`, `coord.software` y `tutor1` a `tutor3`. Los usuarios `area1`, `coord.industrial`, `coord.admin` y `tutor4` a `tutor6` existen unicamente en Supabase.

Configuracion en Render: variable `ConnectionStrings__Postgres` con la cadena del Session pooler de Supabase, `ASPNETCORE_ENVIRONMENT=Production`; para el login con Google, `Google__ClientId` y `Google__ClientSecret`; y para que "Recuperar contrasena" envie el correo, `Smtp__Host`, `Smtp__Puerto`, `Smtp__Usuario` y `Smtp__Clave`. Ninguna clave se guarda en el repositorio.

Scripts ejecutados en Supabase, en este orden (sin los datos masivos): `sql/base/00_base.sql`, `rf01.sql`, `rf02.sql`, `rf03.sql`, `rf04_tutorias.sql`, `rf05_archivos_en_bd.sql`, `rf06_presentaciones_enlaces.sql`, `rf07_un_periodo_activo.sql`; luego `sql/elementos/00_auditoria.sql` y `01` a `05`; al final `sql/base/usuario_contrasena.sql` y `recuperacion_contrasena.sql`. Los 200 000 documentos masivos solo existen en la base local.

Seguridad: la seccion Documentos es solo del administrador; el tutor solo ve y cambia lo que el mismo subio; el coordinador solo ve los documentos de su carrera. Al subir se revisa que el contenido del archivo corresponda a su extension (un .txt renombrado a .pdf se rechaza).

Los cambios se despliegan manualmente en Render con Manual Deploy.

## Modulos

| Requisito | Modulo | Direccion | Responsable |
|---|---|---|---|
| Acceso | Inicio de sesion y cierre de sesion | /Cuenta/Login y /Cuenta/Salir | Roselyn |
| RF-01 | Periodos y categorias documentales | /Periodos/Index y /Categorias/Index | Roselyn |
| RF-02 | Facultades, carreras y usuarios | /Facultades/Index, /Carreras/Index y /Usuarios/Index | Kamila |
| RF-03 | Documentos (subir y consultar) | /Documentos/Index | Mayummy |

## Estructura del proyecto

| Carpeta | Contenido |
|---|---|
| `app/Controllers` | Controladores en C# (logica y validaciones) |
| `app/Models` | Modelos de datos |
| `app/Views` | Vistas Razor (HTML). `Shared/` tiene el menu en pestanas y los layouts |
| `app/Data` | Db.cs: conexion a PostgreSQL y consultas parametrizadas |
| `app/wwwroot/css` | `site.css`: estilos comunes de todas las ventanas |
| `sql/base` | Scripts base y RF: `00_base.sql`, `rf01.sql`, `rf02.sql`, `rf03.sql`, `rf04_tutorias.sql`, `rf05_archivos_en_bd.sql`, `rf06_presentaciones_enlaces.sql`, `rf07_un_periodo_activo.sql`, `usuario_contrasena.sql` |
| `sql/elementos` | Elementos programables: `01_funciones.sql` a `05_procedimientos.sql` |
| `sql/seguridad` | Roles, cuentas y privilegios de PostgreSQL, con sus pruebas (ver su `README.md`) |
| `sql/datos` | `datos_masivos.sql` (prueba de rendimiento, opcional) y `demo_software.sql` (datos de la demostracion de Software) |
| `docs` | Informe final de la entrega anterior, RF-01 a RF-03 (PDF + fuente), `arquitectura.png` (diagrama de arquitectura), `modelo_datos/` (diagrama ER, diccionario de datos y normalizacion) y `borradores/` |
| `evidencias` | Pruebas (rf, elementos, rendimiento, base, seguridad) |

## Guia para las ventanas

### Patron de diseno

- Todas las ventanas usan el mismo `app/wwwroot/css/site.css`. No cambiar colores ni crear CSS propio por cuenta propia: la app debe coincidir con el prototipo de Figma.
- Copiar la estructura de `app/Views/Periodos/Index.cshtml`:
  - `page-head`: titulo de la pagina y boton de accion.
  - `btn-add`: boton de crear.
  - `table-wrap`: contenedor de las tablas de listado.
  - `card`: contenedor de formularios y bloques.
  - `stats` y `stat`: tarjetas de resumen (pagina de Inicio).
- El menu en pestanas esta en `Views/Shared/_Layout.cshtml`. Las vistas no lo repiten.
- Las pantallas de acceso usan `Views/Shared/_LayoutLogin.cshtml`.

### Sesion

- Los controladores nuevos no necesitan configurar nada: la sesion se exige automaticamente.
- Para saber quien inicio sesion, usar `User.Identity.Name` (nombre) y el claim `id_rol` (rol).

### Acceso a la base de datos

- Usar siempre `Db` (`app/Data/Db.cs`) con parametros: `ConsultarAsync` para SELECT y `EjecutarAsync` para INSERT, UPDATE o DELETE.
- Prohibido concatenar texto dentro del SQL.

### Scripts SQL

- Los scripts deben poder ejecutarse varias veces (`CREATE OR REPLACE` o `DROP ... IF EXISTS`).
- Nadie cambia columnas de tablas de otra persona. Si hace falta un cambio, se pide por mensaje al duenio de la tabla.

## Flujo de trabajo en Git

- Cada integrante trabaja en su propia rama.
- Se une a `main` solo cuando su parte funciona y la aplicacion arranca.
- Antes de unir: `git pull origin main`, ejecutar `dotnet run` y comprobar que el login y las demas pantallas siguen funcionando.
- Nunca subir claves: las cadenas de conexion van en `dotnet user-secrets`.

## Seguridad

- PostgreSQL tiene cinco roles con minimo privilegio. La aplicacion puede conectarse con `usr_app`, que no es duena de la base. Ver `sql/seguridad/README.md`.
- Todas las consultas usan parametros. Nunca se arma el SQL pegando texto del usuario.
- Las claves de la base se guardan con `dotnet user-secrets` y no se suben al repositorio.
- Las contrasenas de usuario se guardan cifradas (pgcrypto), nunca en texto plano.
- Las claves foraneas usan `ON DELETE RESTRICT` para no borrar datos que esten en uso.

## Datos de prueba masivos (opcional)

Para probar el rendimiento con 200 000 documentos ficticios, ejecutar despues de `sql/base/rf03.sql`:

```powershell
Get-Content sql\datos\datos_masivos.sql -Raw | docker exec -i postgres_abd psql -v ON_ERROR_STOP=1 -U USUARIO -d repositorioTutorias
```
Los datos llevan el prefijo MASIVO. Es una prueba de diseno: los archivos no existen fisicamente.

## Problemas frecuentes

- **`NETSDK1045`: el SDK no admite .NET 11.** Instalar el SDK de .NET 11 desde https://aka.ms/dotnet/download y abrir una terminal nueva.
- **`28P01` autenticacion password fallo.** La clave guardada con `user-secrets` no coincide con la del contenedor. Si la clave es correcta, comprobar si hay otro PostgreSQL en el puerto 5432 (ver el siguiente punto).
- **Otro PostgreSQL ocupa el puerto 5432.** Ver quien lo usa con `Get-NetTCPConnection -LocalPort 5432 -State Listen | ForEach-Object { Get-Process -Id $_.OwningProcess } | Select-Object Name, Id -Unique`. Debe aparecer `com.docker.backend`. Si aparece `postgres`, detener ese servicio de Windows (PowerShell como administrador: `Stop-Service -Name postgresql-x64-17`) y ejecutar `docker restart postgres_abd`.
- **El puerto 5093 esta ocupado.** Queda una copia anterior de la app abierta. Cerrarla con Ctrl+C o con `Stop-Process -Id NUMERO`.
- **Las vistas V08 a V10 fallan por la columna `anulado`.** Ejecutar antes `sql/base/rf03.sql`, que agrega `anulado`, `motivo_anulacion` y `fecha_anulacion`.
- **Se cerro la sesion despues de reiniciar la app (por ejemplo en Render).** Volver a iniciar sesion. Si un formulario estaba abierto, la app lo manda al inicio de sesion.
- **No se puede iniciar sesion.** Ejecutar `usuario_contrasena.sql` despues de los datos masivos.
- **La pagina no abre (`ERR_CONNECTION_REFUSED`).** La aplicacion no esta corriendo: ejecutar `dotnet run` dentro de la carpeta `app` y no cerrar esa ventana.
- **Git abre Vim al unir ramas.** Escribir `:wq` y Enter, o configurar `git config --global core.editor "code --wait"`.