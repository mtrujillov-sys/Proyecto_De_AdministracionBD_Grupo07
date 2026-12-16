# Repositorio de Tutorias

Aplicacion web para guardar y clasificar los documentos de tutorias por periodo (semestre), para cualquier facultad y carrera.

Proyecto de la materia Administracion de Bases de Datos (UTEQ, 5to nivel, Ingenieria de Software). Grupo 07.

## Integrantes

- Roselyn Sanchez (RF-01: periodos y categorias)
- Kamila Calle (RF-02: facultades, carreras y usuarios)
- Mayummy Trujillo (RF-03: documentos)

## Tecnologias

- C# con ASP.NET Core MVC (.NET 11)
- Npgsql (conector de PostgreSQL) con consultas parametrizadas
- PostgreSQL (se puede ejecutar con Docker)
- Git y GitHub

## Requisitos previos

- .NET SDK 11
- Docker Desktop (o un PostgreSQL instalado)
- Git

## Como ejecutar el proyecto desde cero

Los comandos son para PowerShell, una linea cada uno.

### Paso 1. Clonar el repositorio

```powershell
git clone https://github.com/mtrujillov-sys/Proyecto_De_AdministracionBD_Grupo07.git
cd Proyecto_De_AdministracionBD_Grupo07
```

### Paso 2. Iniciar PostgreSQL con Docker

Cambiar `USUARIO` y `CLAVE` por los propios:

```powershell
docker run --name postgres_abd -e POSTGRES_USER=USUARIO -e POSTGRES_PASSWORD=CLAVE -p 5432:5432 -d postgres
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

Orden obligatorio (dependencias entre tablas/modulos):

```powershell
# Base y RF (tablas)
Get-Content sql\base\00_base.sql -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias
Get-Content sql\base\rf01.sql   -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias
Get-Content sql\base\rf02.sql   -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias
Get-Content sql\base\rf03.sql   -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias

# Elementos programables (50 en total: funciones, disparadores, cursores, vistas, procedimientos)
Get-Content sql\elementos\01_funciones.sql     -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias
Get-Content sql\elementos\02_disparadores.sql  -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias
Get-Content sql\elementos\03_cursores.sql      -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias
Get-Content sql\elementos\04_vistas.sql        -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias
Get-Content sql\elementos\05_procedimientos.sql -Raw | docker exec -i postgres_abd psql -U USUARIO -d repositorioTutorias
```

Notas:
- `rf03.sql` depende de tablas creadas en `rf01.sql` y `rf02.sql`.
- `05_procedimientos.sql` depende de funciones/vistas/tablas de los scripts anteriores.
- `05_procedimientos.sql` incluye P04-P10. P01-P03 (periodos/categorias) no estaban en el repo al momento de ordenar los scripts; ver `sql/_legacy/` y el informe.

### Paso 5. Guardar la cadena de conexion

La clave no se sube a GitHub:

```powershell
dotnet user-secrets set "ConnectionStrings:Postgres" "Host=localhost;Port=5432;Database=repositorioTutorias;Username=USUARIO;Password=CLAVE" --project app
```

### Paso 6. Ejecutar la aplicacion

```powershell
cd app
dotnet run
```

### Paso 7. Abrir el navegador

Abrir la direccion que muestra la consola (por defecto http://localhost:5093).

## Modulos

| Requisito | Modulo | Direccion | Responsable |
|---|---|---|---|
| RF-01 | Periodos y categorias documentales | /Periodos y /Categorias | Roselyn |
| RF-02 | Facultades, carreras y usuarios | /Facultades, /Carreras y /Usuarios | Kamila |
| RF-03 | Documentos (subir y consultar) | /Documentos | Mayummy |

## Estructura del proyecto

| Carpeta | Contenido |
|---|---|
| `app/Controllers` | Controladores en C# (logica y validaciones) |
| `app/Models` | Modelos de datos |
| `app/Views` | Vistas Razor (HTML) |
| `app/Data` | Db.cs: conexion a PostgreSQL y consultas parametrizadas |
| `sql/base` | Scripts base/RF: `00_base.sql`, `rf01.sql`, `rf02.sql`, `rf03.sql` |
| `sql/elementos` | 50 elementos programables: `01_funciones.sql` a `05_procedimientos.sql` |
| `sql/datos` | `datos_masivos.sql` (prueba de rendimiento, opcional) |
| `sql/_legacy` | Copias historicas de scripts por integrante (conservadas, no usadas en la ejecucion principal) |
| `docs` | Informe final (PDF + fuente) y `borradores/` |
| `evidencias` | Capturas de pruebas (rf, elementos, rendimiento, base) |

## Seguridad

- Todas las consultas usan parametros. Nunca se arma el SQL pegando texto del usuario.
- Las claves se guardan con `dotnet user-secrets` y no se suben al repositorio.
- Las claves foraneas usan `ON DELETE RESTRICT` para no borrar datos que esten en uso.

## Datos de prueba masivos (opcional)

Para probar el rendimiento con 200 000 documentos ficticios, ejecutar despues de `sql/base/rf03.sql`:

```powershell
Get-Content sql\datos\datos_masivos.sql -Raw | docker exec -i postgres_abd psql -v ON_ERROR_STOP=1 -U USUARIO -d repositorioTutorias
```

Los datos llevan el prefijo MASIVO. Es una prueba de diseno: los archivos no existen fisicamente.