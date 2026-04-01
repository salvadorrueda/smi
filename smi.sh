#!/usr/bin/env bash
# smi.sh — Script de gestió del Sistema de Missatgeria Instantània (Mattermost)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
COMPOSE_FILE="$SCRIPT_DIR/docker-compose.yml"
ENV_FILE="$SCRIPT_DIR/.env"
MM_CONTAINER="smi-mattermost"

# ── Colors ────────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; RESET='\033[0m'

info()    { echo -e "${CYAN}[INFO]${RESET} $*"; }
ok()      { echo -e "${GREEN}[OK]${RESET}   $*"; }
warn()    { echo -e "${YELLOW}[WARN]${RESET} $*"; }
error()   { echo -e "${RED}[ERROR]${RESET} $*" >&2; }
die()     { error "$*"; exit 1; }

# ── Helpers ───────────────────────────────────────────────────────────────────
check_deps() {
    for cmd in docker curl; do
        command -v "$cmd" &>/dev/null || die "Cal tenir '$cmd' instal·lat."
    done
    docker compose version &>/dev/null || die "Cal tenir 'docker compose' (v2) instal·lat."
}

load_env() {
    [[ -f "$ENV_FILE" ]] || die "Fitxer .env no trobat. Executa: cp .env.example .env i edita'l."
    # shellcheck source=/dev/null
    set -a; source "$ENV_FILE"; set +a
}

compose() {
    docker compose -f "$COMPOSE_FILE" --env-file "$ENV_FILE" "$@"
}

mm_cli() {
    # Executa comandes mmctl dins el contenidor de Mattermost
    docker exec -it "$MM_CONTAINER" mmctl --local "$@"
}

wait_healthy() {
    local max=30 i=0
    info "Esperant que Mattermost estigui operatiu..."
    until docker inspect --format='{{.State.Health.Status}}' "$MM_CONTAINER" 2>/dev/null | grep -q "healthy"; do
        (( i++ >= max )) && die "Temps d'espera exhaurit. Comprova els logs: $0 logs"
        printf '.'
        sleep 5
    done
    echo
}

site_url() {
    load_env
    echo "${MM_SITE_URL:-http://localhost:${MM_PORT:-8065}}"
}

# ── Comandes principals ───────────────────────────────────────────────────────
cmd_init() {
    info "Inicialitzant l'entorn..."
    if [[ -f "$ENV_FILE" ]]; then
        warn "El fitxer .env ja existeix. No es sobreescriu."
    else
        cp "$SCRIPT_DIR/.env.example" "$ENV_FILE"
        ok "Fitxer .env creat. Edita'l abans de continuar ($ENV_FILE)."
        exit 0
    fi
}

cmd_start() {
    check_deps
    load_env
    info "Iniciant els contenidors..."
    compose up -d
    wait_healthy
    ok "Sistema operatiu a $(site_url)"
}

cmd_stop() {
    check_deps
    info "Aturant els contenidors..."
    compose stop
    ok "Sistema aturat."
}

cmd_restart() {
    check_deps
    load_env
    info "Reiniciant els contenidors..."
    compose restart
    wait_healthy
    ok "Sistema reiniciat."
}

cmd_destroy() {
    check_deps
    warn "Aquesta acció eliminarà els contenidors I tots els volums de dades."
    read -rp "Segur que vols continuar? [s/N] " resp
    [[ "${resp,,}" == "s" ]] || { info "Operació cancel·lada."; exit 0; }
    compose down -v
    ok "Contenidors i volums eliminats."
}

cmd_status() {
    check_deps
    compose ps
}

cmd_logs() {
    check_deps
    compose logs --tail=100 -f "${1:-}"
}

cmd_backup() {
    check_deps
    load_env
    local ts; ts="$(date +%Y%m%d_%H%M%S)"
    local backup_dir="$SCRIPT_DIR/backups/$ts"
    mkdir -p "$backup_dir"

    info "Fent còpia de seguretat de la base de dades..."
    docker exec smi-postgres pg_dump \
        -U "${POSTGRES_USER:-mmuser}" \
        "${POSTGRES_DB:-mattermost}" \
        | gzip > "$backup_dir/postgres.sql.gz"

    info "Fent còpia de seguretat de les dades de Mattermost..."
    docker run --rm \
        --volumes-from "$MM_CONTAINER" \
        -v "$backup_dir:/backup" \
        alpine \
        tar czf /backup/mattermost-data.tar.gz /mattermost/data /mattermost/config

    ok "Còpia guardada a: $backup_dir"
}

# ── Gestió d'usuaris ──────────────────────────────────────────────────────────
cmd_user() {
    check_deps
    local action="${1:-help}"
    shift || true

    case "$action" in
        crear)
            local email="${1:?Cal indicar l'email}"
            local username="${2:?Cal indicar el nom d'usuari}"
            local password="${3:?Cal indicar la contrasenya}"
            info "Creant usuari '$username'..."
            mm_cli user create \
                --email "$email" \
                --username "$username" \
                --password "$password"
            ok "Usuari '$username' creat."
            ;;
        llistar)
            mm_cli user list
            ;;
        desactivar)
            local username="${1:?Cal indicar el nom d'usuari}"
            info "Desactivant usuari '$username'..."
            mm_cli user deactivate "$username"
            ok "Usuari '$username' desactivat."
            ;;
        activar)
            local username="${1:?Cal indicar el nom d'usuari}"
            info "Activant usuari '$username'..."
            mm_cli user activate "$username"
            ok "Usuari '$username' activat."
            ;;
        admin)
            local username="${1:?Cal indicar el nom d'usuari}"
            info "Promovent '$username' a administrador del sistema..."
            mm_cli roles system_admin "$username"
            ok "Usuari '$username' és ara administrador."
            ;;
        contrasenya)
            local username="${1:?Cal indicar el nom d'usuari}"
            local password="${2:?Cal indicar la nova contrasenya}"
            info "Canviant contrasenya de '$username'..."
            mm_cli user change-password "$username" --password "$password"
            ok "Contrasenya actualitzada."
            ;;
        *)
            echo -e "${BOLD}Ús: $0 user <acció> [arguments]${RESET}"
            echo
            echo "  crear     <email> <usuari> <contrasenya>   Crea un nou usuari"
            echo "  llistar                                     Llista tots els usuaris"
            echo "  desactivar <usuari>                         Desactiva un usuari"
            echo "  activar    <usuari>                         Activa un usuari"
            echo "  admin      <usuari>                         Promou a administrador"
            echo "  contrasenya <usuari> <nova-contrasenya>     Canvia la contrasenya"
            ;;
    esac
}

# ── Ajuda ─────────────────────────────────────────────────────────────────────
cmd_help() {
    echo -e "${BOLD}SMI — Sistema de Missatgeria Instantània${RESET}"
    echo
    echo -e "${BOLD}Ús:${RESET} $0 <comanda> [opcions]"
    echo
    echo -e "${BOLD}Comandes del sistema:${RESET}"
    echo "  init        Crea el fitxer .env inicial"
    echo "  start       Inicia tots els contenidors"
    echo "  stop        Atura els contenidors"
    echo "  restart     Reinicia els contenidors"
    echo "  status      Mostra l'estat dels contenidors"
    echo "  logs [srv]  Mostra els logs (en temps real)"
    echo "  backup      Fa una còpia de seguretat"
    echo "  destroy     Elimina contenidors i dades (irreversible)"
    echo
    echo -e "${BOLD}Gestió d'usuaris:${RESET}"
    echo "  user crear     <email> <usuari> <contrasenya>"
    echo "  user llistar"
    echo "  user desactivar <usuari>"
    echo "  user activar    <usuari>"
    echo "  user admin      <usuari>"
    echo "  user contrasenya <usuari> <nova-contrasenya>"
    echo
    echo -e "${BOLD}Exemples:${RESET}"
    echo "  $0 init"
    echo "  $0 start"
    echo "  $0 user crear joan@empresa.cat joan SecurePass123!"
    echo "  $0 logs mattermost"
    echo "  $0 backup"
}

# ── Punt d'entrada ────────────────────────────────────────────────────────────
main() {
    local cmd="${1:-help}"
    shift || true

    case "$cmd" in
        init)       cmd_init "$@" ;;
        start)      cmd_start "$@" ;;
        stop)       cmd_stop "$@" ;;
        restart)    cmd_restart "$@" ;;
        status)     cmd_status "$@" ;;
        logs)       cmd_logs "$@" ;;
        backup)     cmd_backup "$@" ;;
        destroy)    cmd_destroy "$@" ;;
        user)       cmd_user "$@" ;;
        help|--help|-h) cmd_help ;;
        *)          error "Comanda desconeguda: '$cmd'"; cmd_help; exit 1 ;;
    esac
}

main "$@"
