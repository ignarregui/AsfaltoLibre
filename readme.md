# AsfaltoLibre 🏍️

Base de datos pública y colaborativa de tramos de carretera para moteros.
El objetivo es construir una fuente de información revisada por moteros reales que sirva como base para generar rutas mediante IA.

---
## Declaración de IA

Para el desarrollo del proyecto se ha utilizado inteligencia artifical generativa en la escritura del código. Todo el código es revisado como paso previo a la subida del repositorio.


## ¿Cómo funciona?

El objetivo es almacenar, clasificar y puntuar tramos de carretera. Dichos tramos pueden ser utilizados para la construcción de rutas personalizadas.

El repositorio agrega fuentes públicas de conocimiento además de los tramos subidos por la comunidad. Actualmente cualquiera puede compartir sus propios tramos.

---

## Arquitectura

```
Formulario web (GitHub Pages)
        ↓
Supabase (PostgreSQL en la nube)
        ↓
FastAPI  (próximamente)
        ↓
LLM — generación de rutas (próximamente)
```

---

## Modelo de datos

### `zone` — zonas geográficas
Agrupaciones geográficas de referencia. Ejemplos: Sierra Norte de Madrid, Las Alpujarras, La Vera.

| Campo | Tipo | Descripción |
|---|---|---|
| id | UUID | Clave primaria |
| name | VARCHAR(100) | Nombre de la zona |
| region | VARCHAR(100) | Comunidad autónoma |
| country | VARCHAR(50) | País (default: Spain) |
| description | TEXT | Descripción para contexto del LLM |
| created_at | TIMESTAMP | |
| updated_at | TIMESTAMP | |

### `segment` — tramos (átomo del sistema)

| Campo | Tipo | Descripción |
|---|---|---|
| id | UUID | Clave primaria |
| name | VARCHAR(150) | Nombre descriptivo del tramo |
| road_code | VARCHAR(30) | Código de la vía (M-506, N-110...) |
| start_point | VARCHAR(100) | Localidad o referencia de inicio |
| end_point | VARCHAR(100) | Localidad o referencia de fin |
| start_lat | DECIMAL(9,6) | Latitud del punto de inicio |
| start_lon | DECIMAL(9,6) | Longitud del punto de inicio |
| end_lat | DECIMAL(9,6) | Latitud del punto de fin |
| end_lon | DECIMAL(9,6) | Longitud del punto de fin |
| distance_km | DECIMAL(5,2) | Distancia aproximada en km |
| zone | VARCHAR(150) | Zona geográfica en texto libre |
| surface_type | VARCHAR(30) | asphalt / gravel / mixed |
| surface_condition | VARCHAR(30) | good / regular / poor |
| difficulty | SMALLINT | 1 (fácil) a 5 (experto) |
| traffic_level | VARCHAR(20) | low / medium / high |
| recommended_seasons | VARCHAR(50) | Estaciones recomendadas (spring, autumn...) |
| description | TEXT | Descripción libre — campo clave para el LLM |
| contributor | VARCHAR(100) | Alias del motero que aportó el tramo |
| status | VARCHAR(20) | pending / validated / rejected |
| created_at | TIMESTAMP | |
| updated_at | TIMESTAMP | |

### `point_of_interest` — puntos de interés

| Campo | Tipo | Descripción |
|---|---|---|
| id | UUID | Clave primaria |
| segment_id | UUID | FK → segment |
| name | VARCHAR(150) | Nombre del punto |
| type | VARCHAR(50) | viewpoint / gas / restaurant / rest / workshop / other |
| description | TEXT | |
| lat | DECIMAL(9,6) | |
| lon | DECIMAL(9,6) | |
| created_at | TIMESTAMP | |

### `rating` — valoraciones de la comunidad

| Campo | Tipo | Descripción |
|---|---|---|
| id | UUID | Clave primaria |
| segment_id | UUID | FK → segment |
| contributor | VARCHAR(100) | |
| score | SMALLINT | 1 a 5 |
| comment | TEXT | |
| created_at | TIMESTAMP | |

---

## Estructura del repositorio

```
moto-db/
├── docker/
│   └── docker-compose.yml           # Levanta PostgreSQL en local
├── db/
│   └── migrations/
│       └── 001_initial_schema.sql   # Schema completo
├── docs/
│   └── index.html                   # Formulario público de contribución
└── README.md
```

---

## Entorno local (desarrollo)

### Requisitos

- [Docker Desktop](https://www.docker.com/products/docker-desktop/)
- [DBeaver](https://dbeaver.io/) — opcional, para explorar la base de datos visualmente

### Arrancar PostgreSQL

```bash
cd docker
docker compose up -d
```

Verifica que el contenedor está corriendo:

```bash
docker ps
# Deberías ver moto_db en estado Up
```

### Ejecutar el schema

Desde DBeaver o desde terminal:

```bash
docker exec -i moto_db psql -U motouser -d motodb < db/migrations/001_initial_schema.sql
```

### Conexión con DBeaver

| Campo    | Valor     |
|----------|-----------|
| Host     | localhost |
| Port     | 5432      |
| Database | motodb    |
| User     | motouser  |
| Password | motopass  |

### Parar el entorno

```bash
cd docker
docker compose down
```

Para eliminar también los datos:

```bash
docker compose down -v
```

---

## Base de datos 

La base de datos de producción está hospedada en [Supabase](https://supabase.com).

El schema es idéntico al local. Para aplicarlo en un proyecto Supabase nuevo
ve al **SQL Editor** y ejecuta `db/migrations/001_initial_schema.sql`.

---



## Contribuir al proyecto

### Aportar un tramo

La forma mas sencilla es añadiendo tus tramos a través del formulario disponible.

```
https://ignarregui.github.io/AsfaltoLibre/
```

Cualquier motero puede enviar un tramo. Los envíos entran con `status = pending`
y son revisados a mano 

### Contribuir al desarrollo

1. Haz fork del repositorio
2. Crea una rama para tu cambio
3. Abre un Pull Request describiendo qué propones y por qué

Cualquier cambio al schema debe ir acompañado de su correspondiente migración SQL en `db/migrations/`.

---

## Roadmap

- [x] Modelo de datos inicial
- [x] Entorno local con Docker
- [x] Base de datos en la nube (Supabase)
- [x] Formulario público de contribución (GitHub Pages)
- [ ] API REST con FastAPI
- [ ] Scrapping para alimentar la BBDD
- [ ] Generación de rutas mediante LLM
- [ ] Sistema de validación comunitaria

