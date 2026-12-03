#!/bin/sh
# install.sh - instalador do lives (Termux, Arch, Debian/Ubuntu, Fedora)
# Uso: sh install.sh [--no-deps]

set -u

NO_DEPS=0
[ "${1:-}" = "--no-deps" ] && NO_DEPS=1

STRIPCHAT_URL="https://raw.githubusercontent.com/nbtu/Streamlink-Stripchat-Plugin/main/stripchat.py"
STRIPCHAT_FALLBACK_URL="https://raw.githubusercontent.com/dudu-martins/lives-recorder/main/streamlink-plugins/stripchat.py"
SCRIPT_DIR=$(cd "$(dirname "$0")" 2>/dev/null && pwd || echo .)

say() { printf '%s\n' "$*"; }
err() { printf 'ERRO: %s\n' "$*" >&2; }

expand_path() {
    case $1 in
        "~")   printf '%s\n' "$HOME" ;;
        "~/"*) printf '%s\n' "$HOME/${1#"~/"}" ;;
        *)     printf '%s\n' "$1" ;;
    esac
}

# ask "pergunta" "padrao" -> imprime a resposta (prompt vai para stderr)
ask() {
    printf '%s\n  [ENTER = padrao: %s]: ' "$1" "$2" >&2
    IFS= read -r ans || ans=""
    [ -n "$ans" ] || ans=$2
    expand_path "$ans"
}

ask_yn() {
    printf '%s [S/n]: ' "$1" >&2
    IFS= read -r ans || ans=""
    case $ans in [nN]*) return 1 ;; *) return 0 ;; esac
}

# ---------- deteccao do sistema ----------
detect_system() {
    if [ -n "${TERMUX_VERSION:-}" ] || [ -d /data/data/com.termux/files/usr ]; then
        SYSTEM=termux
        return
    fi
    if [ ! -r /etc/os-release ]; then
        SYSTEM=unknown
        return
    fi
    . /etc/os-release
    ids=" ${ID:-} ${ID_LIKE:-} "
    case $ids in
        *" arch "*)                    SYSTEM=arch ;;
        *" debian "*|*" ubuntu "*)     SYSTEM=debian ;;
        *" fedora "*)                  SYSTEM=fedora ;;
        *)                             SYSTEM=unknown ;;
    esac
}

# ---------- dependencias ----------
SUDO=""
setup_sudo() {
    if [ "$(id -u)" -ne 0 ]; then
        command -v sudo >/dev/null 2>&1 || { err "sudo nao encontrado. Rode como root ou instale o sudo."; exit 1; }
        SUDO=sudo
    fi
}

install_deps() {
    case $SYSTEM in
        termux)
            pkg install -y python python-pip ffmpeg curl || return 1
            # lxml pronto do pkg evita compilar pelo pip; se faltar, instala o necessario para compilar
            pkg install -y python-lxml || pkg install -y clang libxml2 libxslt || return 1
            # o pacote streamlink nao existe no pkg do Termux: instala via pip
            pip install --upgrade streamlink || return 1
            if [ ! -d "$HOME/storage/shared" ]; then
                say "Pedindo acesso ao armazenamento (aceite a permissao no Android)..."
                termux-setup-storage
                sleep 3
            fi
            ;;
        arch)
            setup_sudo
            $SUDO pacman -S --needed --noconfirm streamlink ffmpeg curl || return 1
            ;;
        debian)
            setup_sudo
            $SUDO apt-get update || return 1
            $SUDO apt-get install -y ffmpeg curl pipx python3-venv || return 1
            pipx install streamlink || pipx upgrade streamlink || return 1
            pipx ensurepath >/dev/null 2>&1
            PATH="$HOME/.local/bin:$PATH"
            export PATH
            ;;
        fedora)
            setup_sudo
            $SUDO dnf install -y streamlink curl || return 1
            if ! command -v ffmpeg >/dev/null 2>&1; then
                $SUDO dnf install -y ffmpeg-free || return 1
            fi
            ;;
    esac
}

# ---------- arquivos embutidos ----------
write_lives() {
cat > "$1" <<'__LIVES_EOF__'
#!/bin/sh
# Uso: lives <link|usuario|cb:usuario|cam4:usuario|sc:usuario> [qualidade]

[ $# -ge 1 ] || { echo "Uso: lives <link|usuario|cb:usuario|cam4:usuario|sc:usuario> [qualidade]" >&2; exit 1; }

input=$1
quality=${2:-best}

# Detecta o site (prefixo, dominio da URL ou Stripchat por padrao)
case $input in
    cb:*|chaturbate:*) site=Chaturbate; input=${input#*:} ;;
    cam4:*)            site=Cam4;       input=${input#*:} ;;
    sc:*|stripchat:*)  site=Stripchat;  input=${input#*:} ;;
    *chaturbate.com*)  site=Chaturbate ;;
    *cam4.com*)        site=Cam4 ;;
    *stripchat.com*)   site=Stripchat ;;
    *)                 site=Stripchat ;;
esac

name=${input%%[?#]*}
name=${name%/}
name=${name##*/}

case $name in
    ''|*[!A-Za-z0-9._-]*)
        echo "Nao consegui extrair um nome valido de: $input" >&2
        exit 1
        ;;
esac

case $site in
    Chaturbate) url="https://chaturbate.com/$name/" ;;
    Cam4)       url="https://www.cam4.com/$name" ;;
    Stripchat)  url="https://stripchat.com/$name" ;;
esac

dir="__BASE_DIR__/$site/$name"
mkdir -p "$dir" || { echo "Falha ao criar $dir (no Termux, rode termux-setup-storage)" >&2; exit 1; }

# o PID evita colisao se duas gravacoes comecarem no mesmo segundo
base="d-$(date +%Y%m%d-%H%M%S)-$$"
out="$dir/$base.ts"
mkv="$dir/$base.mkv"
echo "[$site] Gravando em: $out"

# Ctrl+C para o streamlink, mas o script continua para converter o arquivo
trap ':' INT

streamlink "$url" "$quality" -o "$out"
status=$?

if [ -s "$out" ]; then
    echo "Convertendo para MKV: $mkv"
    if ffmpeg -nostdin -hide_banner -loglevel error -y -i "$out" -c copy "$mkv" && [ -s "$mkv" ]; then
        rm -f "$out"
        echo "Pronto: $mkv"
    else
        echo "Falha na conversao. Mantendo o arquivo .ts: $out" >&2
        rm -f "$mkv"
    fi
else
    rm -f "$out"
fi

exit $status
__LIVES_EOF__
}

write_livesfix() {
cat > "$1" <<'__LIVESFIX_EOF__'
#!/bin/sh
# Uso: livesfix [arquivo.ts | pasta ...]
# Sem argumentos: procura .ts na pasta base de downloads

[ $# -ge 1 ] || set -- "__BASE_DIR__"

ok=0; fail=0; skip=0

convert() {
    ts=$1
    mkv="${ts%.ts}.mkv"

    if [ ! -s "$ts" ]; then
        echo "Vazio, removendo: $ts"
        rm -f "$ts"
        return
    fi

    if [ -s "$mkv" ]; then
        echo "MKV ja existe, pulando: $mkv" >&2
        skip=$((skip + 1))
        return
    fi

    echo "Convertendo: $ts"
    if ffmpeg -nostdin -hide_banner -loglevel error -y -i "$ts" -c copy "$mkv" && [ -s "$mkv" ]; then
        rm -f "$ts"
        echo "Pronto: $mkv"
        ok=$((ok + 1))
    else
        echo "Falhou, mantendo o .ts: $ts" >&2
        rm -f "$mkv"
        fail=$((fail + 1))
    fi
}

tmp=$(mktemp) || exit 1
for target in "$@"; do
    if [ -d "$target" ]; then
        find "$target" -type f -name '*.ts' >> "$tmp"
    elif [ -f "$target" ]; then
        case $target in
            *.ts) echo "$target" >> "$tmp" ;;
            *)    echo "Ignorado (nao e .ts): $target" >&2 ;;
        esac
    else
        echo "Nao encontrado: $target" >&2
    fi
done

while IFS= read -r f; do
    convert "$f"
done < "$tmp"
rm -f "$tmp"

echo
echo "Convertidos: $ok | Falhas: $fail | Pulados: $skip"
[ "$fail" -eq 0 ]
__LIVESFIX_EOF__
}

write_livesdown() {
cat > "$1" <<'__LIVESDOWN_EOF__'
livesdown() {
    if [[ $# -eq 0 ]]; then
        echo "Uso: livesdown <link|usuario|cb:usuario|cam4:usuario> [qualidade]"
        echo "   Exemplo: livesdown https://chaturbate.com/modelo/"
        return 1
    fi

    local stop=0 code start elapsed
    local delay=5
    local max=120

    echo "Iniciando gravacao: $1"
    echo "   Pressione Ctrl+C para parar."
    echo ""

    trap 'stop=1' INT

    while [[ $stop -eq 0 ]]; do
        start=$SECONDS
        lives "$@"
        code=$?

        [[ $stop -eq 1 ]] && break

        elapsed=$(( SECONDS - start ))
        if (( elapsed >= 60 )); then
            delay=5
        fi

        echo
        echo "lives encerrou (codigo: $code, durou ${elapsed}s). Reiniciando em ${delay}s... (Ctrl+C para parar)"
        sleep "$delay"

        if (( elapsed < 60 )); then
            delay=$(( delay * 2 > max ? max : delay * 2 ))
        fi
    done

    trap - INT
    echo
    echo "Gravacao encerrada pelo usuario."
    return 0
}
__LIVESDOWN_EOF__
}

write_chaturbate() {
cat > "$1" <<'__CB_EOF__'
import logging
import re
import uuid

from streamlink.plugin import Plugin, pluginmatcher
from streamlink.stream.hls import HLSStream

log = logging.getLogger(__name__)

API_HLS = "https://chaturbate.com/get_edge_hls_url_ajax/"


@pluginmatcher(re.compile(
    r"https?://(?:\w+\.)?chaturbate\.com/(?P<username>\w+)"
))
class Chaturbate(Plugin):
    def _get_streams(self):
        username = self.match["username"]
        token = uuid.uuid4().hex.upper()[:32]

        headers = {
            "Content-Type": "application/x-www-form-urlencoded",
            "X-CSRFToken": token,
            "X-Requested-With": "XMLHttpRequest",
            "Referer": self.url,
        }
        cookies = {"csrftoken": token}
        data = {"room_slug": username, "bandwidth": "high"}

        res = self.session.http.post(API_HLS, headers=headers, cookies=cookies, data=data)
        info = self.session.http.json(res)

        status = info.get("room_status")
        url = info.get("url")
        log.info(f"Stream status: {status}")
        log.debug(f"Playlist URL: {url}")

        if info.get("success") and status == "public" and url:
            return HLSStream.parse_variant_playlist(self.session, url)


__plugin__ = Chaturbate
__CB_EOF__
}

write_cam4() {
cat > "$1" <<'__CAM4_EOF__'
import logging
import re

from streamlink.plugin import Plugin, pluginmatcher
from streamlink.stream.hls import HLSStream

log = logging.getLogger(__name__)

STREAM_INFO = "https://www.cam4.com/rest/v1.0/profile/{0}/streamInfo"
INFO_URL = "https://www.cam4.com/rest/v1.0/search/performer/{0}"


@pluginmatcher(re.compile(
    r"https?://(?:\w+\.)?cam4\.com/(?P<username>\w+)"
))
class Cam4(Plugin):
    def _get_streams(self):
        username = self.match["username"]

        res = self.session.http.get(INFO_URL.format(username))
        data = self.session.http.json(res)

        online = data.get("online")
        log.info(f"Stream status: {'online' if online else 'offline'}")
        if not online:
            return

        res = self.session.http.get(STREAM_INFO.format(username))
        data = self.session.http.json(res)

        if data.get("canUseCDN") and data.get("cdnURL"):
            url = data["cdnURL"]
            log.debug(f"Playlist URL: {url}")
            return HLSStream.parse_variant_playlist(self.session, url)

        log.info("Access: private")


__plugin__ = Cam4
__CAM4_EOF__
}

# ---------- helpers de instalacao ----------
backup_if_exists() {
    [ -f "$1" ] && cp "$1" "$1.bak"
    return 0
}

check_bin_dir() {
    case $1 in
        *bash_functions*)
            err "Nao instale executaveis em uma pasta carregada com 'source' (bash_functions)."
            return 1
            ;;
    esac
    return 0
}

ask_bin_dir() {
    while :; do
        d=$(ask "$1" "$2")
        check_bin_dir "$d" && break
    done
    printf '%s\n' "$d"
}

check_chars() {
    case $1 in
        *'"'*|*'$'*|*'`'*|*'\'*|*'|'*|*'&'*)
            return 1 ;;
    esac
    return 0
}

is_stripchat_plugin() {
    grep -q "class Stripchat" "$1" 2>/dev/null
}

# Obtem o plugin do Stripchat em $1: 1) repositorio do autor; 2) copia local (clone); 3) copia de reserva do projeto
get_stripchat() {
    dest=$1
    if curl -fsSL "$STRIPCHAT_URL" -o "$dest" 2>/dev/null && is_stripchat_plugin "$dest"; then
        say "Plugin stripchat baixado (versao mais recente do autor)."
        return 0
    fi
    say "Nao consegui baixar do repositorio do autor; tentando a copia de reserva..."
    if is_stripchat_plugin "$SCRIPT_DIR/streamlink-plugins/stripchat.py"; then
        if cp "$SCRIPT_DIR/streamlink-plugins/stripchat.py" "$dest"; then
            say "Plugin stripchat instalado da copia local de reserva."
            return 0
        fi
    fi
    if curl -fsSL "$STRIPCHAT_FALLBACK_URL" -o "$dest" 2>/dev/null && is_stripchat_plugin "$dest"; then
        say "Plugin stripchat baixado da copia de reserva do projeto."
        return 0
    fi
    return 1
}

# ---------- principal ----------
detect_system
say "Sistema detectado: $SYSTEM"
if [ "$SYSTEM" = "unknown" ]; then
    err "Sistema nao suportado (suportados: Termux, Arch, Debian/Ubuntu, Fedora e derivados)."
    exit 1
fi

# Padroes por sistema.
# Linux: o Streamlink ja carrega plugins de ${XDG_DATA_HOME:-~/.local/share}/streamlink/plugins, sem config.
# Termux: usa ~/.config/streamlink/plugins e o instalador cria o config apontando para ela.
if [ "$SYSTEM" = "termux" ]; then
    DEF_BIN="${PREFIX:-/data/data/com.termux/files/usr}/bin"
    DEF_BASE="$HOME/storage/shared/Porno"
    DEF_PLUGINS="$HOME/.config/streamlink/plugins"
else
    DEF_BIN="$HOME/.local/bin"
    DEF_BASE="$HOME/Videos/Lives"
    DEF_PLUGINS="${XDG_DATA_HOME:-$HOME/.local/share}/streamlink/plugins"
fi
SL_CONF="${XDG_CONFIG_HOME:-$HOME/.config}/streamlink/config"

say ""
LIVES_DIR=$(ask_bin_dir "Onde instalar o 'lives'?" "$DEF_BIN")
LIVESFIX_DIR=$(ask_bin_dir "Onde instalar o 'livesfix'?" "$LIVES_DIR")

while :; do
    BASE_DIR=$(ask "Pasta base dos downloads (serao criadas subpastas por site e modelo):" "$DEF_BASE")
    check_chars "$BASE_DIR" && break
    err "O caminho nao pode conter aspas, \$, crase, \\, | ou &."
done
PLUGIN_DIR=$(ask "Pasta dos plugins do Streamlink (ENTER usa a pasta padrao do sistema):" "$DEF_PLUGINS")

# O config so e necessario no Termux ou quando a pasta nao e a padrao do Streamlink
NEED_CONF=0
if [ "$SYSTEM" = "termux" ] || [ "$PLUGIN_DIR" != "$DEF_PLUGINS" ]; then
    NEED_CONF=1
fi

INSTALL_LIVESDOWN=0
if ask_yn "Instalar a funcao 'livesdown' (loop com backoff) em ~/.bash_functions?"; then
    INSTALL_LIVESDOWN=1
fi

say ""
say "Resumo:"
say "  lives     -> $LIVES_DIR"
say "  livesfix  -> $LIVESFIX_DIR"
say "  downloads -> $BASE_DIR"
say "  plugins   -> $PLUGIN_DIR"
if [ "$NEED_CONF" -eq 1 ]; then
    say "  config    -> $SL_CONF (plugin-dir=$PLUGIN_DIR)"
else
    say "  config    -> nao necessario (pasta padrao do Streamlink)"
fi
ask_yn "Continuar?" || { say "Cancelado."; exit 0; }

# dependencias
if [ "$NO_DEPS" -eq 0 ]; then
    say ""
    say "Instalando dependencias..."
    install_deps || { err "Falha ao instalar dependencias."; exit 1; }
else
    say "(--no-deps: pulando instalacao de dependencias)"
fi

# plugins
mkdir -p "$PLUGIN_DIR" || exit 1
for p in chaturbate cam4; do
    backup_if_exists "$PLUGIN_DIR/$p.py"
done
write_chaturbate "$PLUGIN_DIR/chaturbate.py"
write_cam4 "$PLUGIN_DIR/cam4.py"
say "Plugins chaturbate e cam4 instalados em $PLUGIN_DIR"

tmpfile=$(mktemp)
if get_stripchat "$tmpfile"; then
    backup_if_exists "$PLUGIN_DIR/stripchat.py"
    mv "$tmpfile" "$PLUGIN_DIR/stripchat.py"
    chmod 644 "$PLUGIN_DIR/stripchat.py"
else
    rm -f "$tmpfile"
    err "Nao consegui obter o plugin do Stripchat. Baixe manualmente: $STRIPCHAT_URL"
fi

# config do streamlink: cria/atualiza apenas quando necessario
if [ "$NEED_CONF" -eq 1 ]; then
    mkdir -p "$(dirname "$SL_CONF")" || exit 1
    if grep -Fxq "plugin-dir=$PLUGIN_DIR" "$SL_CONF" 2>/dev/null; then
        say "O config ja aponta para $PLUGIN_DIR."
    else
        backup_if_exists "$SL_CONF"
        printf 'plugin-dir=%s\n' "$PLUGIN_DIR" >> "$SL_CONF"
        say "plugin-dir=$PLUGIN_DIR gravado em $SL_CONF"
    fi
fi

# lives e livesfix
mkdir -p "$LIVES_DIR" "$LIVESFIX_DIR" "$BASE_DIR" || exit 1
esc=$(printf '%s' "$BASE_DIR" | sed 's/[&|\\]/\\&/g')

for pair in "lives:$LIVES_DIR" "livesfix:$LIVESFIX_DIR"; do
    prog=${pair%%:*}
    dest=${pair#*:}/$prog
    backup_if_exists "$dest"
    "write_$prog" "$dest.tmp"
    sed "s|__BASE_DIR__|$esc|g" "$dest.tmp" > "$dest"
    rm -f "$dest.tmp"
    chmod +x "$dest"
    say "Instalado: $dest"
done

# livesdown
if [ "$INSTALL_LIVESDOWN" -eq 1 ]; then
    mkdir -p "$HOME/.bash_functions"
    backup_if_exists "$HOME/.bash_functions/livesdown.sh"
    write_livesdown "$HOME/.bash_functions/livesdown.sh"
    say "Instalado: $HOME/.bash_functions/livesdown.sh"
    if [ -f "$HOME/.bash_functions/stct.sh" ]; then
        say "Aviso: encontrei o stct.sh antigo em ~/.bash_functions. Ele foi substituido pelo livesdown; remova-o e a linha dele no ~/.bashrc se existir."
    fi
    if grep -q 'livesdown' "$HOME/.bashrc" 2>/dev/null; then
        say "Seu ~/.bashrc ja carrega o livesdown; nao alterei."
    else
        printf '\n# livesdown (lives)\n[ -f "$HOME/.bash_functions/livesdown.sh" ] && . "$HOME/.bash_functions/livesdown.sh"\n' >> "$HOME/.bashrc"
        say "Adicionado ao ~/.bashrc. Rode: source ~/.bashrc"
    fi
    case ${SHELL:-bash} in
        */bash|bash) ;;
        *) say "Aviso: seu shell padrao (${SHELL}) nao e o Bash. O livesdown foi adicionado so ao ~/.bashrc; rode 'bash' para usa-lo ou carregue ~/.bash_functions/livesdown.sh no arquivo de inicializacao do seu shell." ;;
    esac
fi

# avisos finais
for d in "$LIVES_DIR" "$LIVESFIX_DIR"; do
    case ":$PATH:" in
        *":$d:"*) ;;
        *) say "Aviso: $d nao esta no PATH. Adicione ao seu shell." ;;
    esac
done

# verificacao: o streamlink enxerga os tres plugins?
if command -v streamlink >/dev/null 2>&1; then
    plist=$(streamlink --plugins 2>/dev/null)
    missing=""
    for p in chaturbate cam4 stripchat; do
        printf '%s\n' "$plist" | grep -qi "$p" || missing="$missing $p"
    done
    if [ -z "$missing" ]; then
        say "Verificacao: o Streamlink carregou os plugins chaturbate, cam4 e stripchat."
    else
        say "Aviso: o Streamlink nao listou:$missing. Confira $PLUGIN_DIR e $SL_CONF."
    fi
else
    say "Aviso: streamlink nao esta no PATH; nao consegui verificar os plugins."
fi

say ""
say "Pronto. Teste com: streamlink --plugins | grep -i -E 'chaturbate|cam4|stripchat'"
say "Uso: lives cb:usuario | lives cam4:usuario | lives usuario | livesdown cb:usuario"
