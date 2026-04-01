# SMI — Sistema de Missatgeria Instantània

Sistema de missatgeria instantània per a xarxes internes basat en **Mattermost** i **Docker**.

---

## Requeriments

| Requisit | Versió mínima |
|---|---|
| Docker Engine | 24.0 o superior |
| Docker Compose (plugin v2) | 2.20 o superior |
| Sistema operatiu | Linux (recomanat), macOS o Windows amb WSL2 |
| RAM | 2 GB lliures com a mínim |
| Espai en disc | 5 GB lliures com a mínim |

Comprova que tens les versions correctes:

```bash
docker --version
docker compose version
```

---

## Instal·lació inicial

### 1. Clona o copia els fitxers del projecte

```
smi/
├── docker-compose.yml
├── .env.example
├── smi.sh
└── README.md
```

### 2. Crea i edita el fitxer de configuració

```bash
./smi.sh init
```

Edita el fitxer `.env` generat i **canvia obligatòriament** la contrasenya:

```bash
nano .env
```

Camps principals:

```ini
POSTGRES_PASSWORD=canvia_aquesta_contrasenya   # obligatori canviar
MM_SITE_URL=http://192.168.1.100:8065          # IP o domini de la teva xarxa
MM_PORT=8065                                   # port d'accés
```

### 3. Inicia el sistema

```bash
./smi.sh start
```

El sistema tarda uns 60 segons en estar operatiu. Quan acabi, obre el navegador a l'adreça configurada a `MM_SITE_URL` (per defecte `http://localhost:8065`).

La primera vegada, Mattermost et guiarà per crear el compte d'administrador.

---

## Gestió del sistema

### Iniciar

```bash
./smi.sh start
```

### Aturar

```bash
./smi.sh stop
```

### Reiniciar

```bash
./smi.sh restart
```

### Veure l'estat dels contenidors

```bash
./smi.sh status
```

### Veure els logs en temps real

```bash
# Tots els serveis
./smi.sh logs

# Només Mattermost
./smi.sh logs mattermost

# Només PostgreSQL
./smi.sh logs postgres
```

### Eliminar tot (contenidors + dades)

> **Atenció:** aquesta acció és irreversible. Elimina tots els missatges i usuaris.

```bash
./smi.sh destroy
```

---

## Còpies de seguretat

```bash
./smi.sh backup
```

Les còpies es guarden a `backups/<timestamp>/` i contenen:
- `postgres.sql.gz` — volcant complet de la base de dades
- `mattermost-data.tar.gz` — fitxers pujats i configuració

---

## Gestió d'usuaris

### Crear un usuari nou

```bash
./smi.sh user crear <email> <nom_usuari> <contrasenya>
```

Exemple:

```bash
./smi.sh user crear joan@empresa.cat joan SecurePass123!
```

### Llistar tots els usuaris

```bash
./smi.sh user llistar
```

### Desactivar un usuari

L'usuari no pot iniciar sessió però les seves dades es conserven.

```bash
./smi.sh user desactivar joan
```

### Activar un usuari desactivat

```bash
./smi.sh user activar joan
```

### Promoure a administrador del sistema

```bash
./smi.sh user admin joan
```

### Canviar la contrasenya d'un usuari

```bash
./smi.sh user contrasenya joan NovaContrasenya456!
```

---

## Accés a Mattermost

| Client | Com accedir |
|---|---|
| Navegador web | Obre `http://<ip-servidor>:<port>` |
| App d'escriptori | Descarrega des de [mattermost.com/download](https://mattermost.com/download/) |
| App mòbil | Disponible a App Store i Google Play |

Per accedir des d'altres màquines de la xarxa interna, substitueix `localhost` per la IP del servidor on s'executa Docker.

---

## Arquitectura

```
┌─────────────────────────────────────┐
│           xarxa interna             │
│                                     │
│  navegador / app  ──► :8065         │
└──────────────────────┬──────────────┘
                       │
              ┌────────▼────────┐
              │   Mattermost    │  contenidor: smi-mattermost
              │   (port 8065)   │
              └────────┬────────┘
                       │
              ┌────────▼────────┐
              │   PostgreSQL    │  contenidor: smi-postgres
              │   (port intern) │
              └─────────────────┘
```

Les dades es guarden en volums Docker gestionats:

| Volum | Contingut |
|---|---|
| `postgres-data` | Base de dades |
| `mattermost-data` | Fitxers pujats |
| `mattermost-config` | Configuració del servidor |
| `mattermost-logs` | Registres |
| `mattermost-plugins` | Complements instal·lats |

---

## Resolució de problemes

**El sistema no arrenca**
```bash
./smi.sh logs
```

**Mattermost triga a respondre**
El primer inici pot trigar fins a 2 minuts. Espera i refresca el navegador.

**Error de connexió a la base de dades**
Comprova que `POSTGRES_PASSWORD` al fitxer `.env` és la mateixa que quan es van crear els volums. Si has canviat la contrasenya amb volums ja existents, elimina els volums i torna a iniciar:
```bash
./smi.sh destroy
./smi.sh start
```

**Veure totes les comandes disponibles**
```bash
./smi.sh help
```
