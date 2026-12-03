# lives-recorder

Gravador de lives para **Termux (Android)**, **Linux (Arch, Debian/Ubuntu e Fedora)** e **Windows (PowerShell, sem WSL)**, baseado em [Streamlink](https://streamlink.github.io/) e [ffmpeg](https://ffmpeg.org/). Suporta **Stripchat**, **Chaturbate** e **Cam4** com um único comando.

> Projeto desenvolvido por Dudu Martins, com co-autoria e assistência do Perplexity.

**Para instalação no Windows, veja [aqui](windows/README.md).**

---

## Sumário

- [Recursos](#recursos)
- [Sistemas suportados](#sistemas-suportados)
- [Instalação](#instalação)
- [Uso](#uso)
- [Como funciona](#como-funciona)
- [Estrutura do repositório](#estrutura-do-repositório)
- [Solução de problemas](#solução-de-problemas)
- [Aviso legal](#aviso-legal)
- [Créditos](#créditos)

---

## Recursos

- Um único comando (`lives`) para três sites; o site é detectado pela URL ou por um prefixo.
- Grava em TS e converte para MKV sem reencodar (`ffmpeg -c copy`).
- Só apaga o arquivo TS se a conversão der certo; em caso de falha, o TS é mantido.
- Ctrl+C interrompe a gravação e **converte o que foi gravado** em seguida.
- `livesdown`: reinicia a gravação em loop, com espera crescente (backoff) para reduzir o risco de bloqueio por excesso de requisições.
- `livesfix`: converte arquivos TS que ficaram pendentes.
- Instalador interativo que reconhece o sistema, instala as dependências e os plugins e ajusta as pastas e o Streamlink.

## Sistemas suportados

| Sistema | Gerenciador | Observação |
|---|---|---|
| Termux (Android) | `pkg` + `pip` | O Streamlink não existe no `pkg` e é instalado via `pip`. Pasta padrão em `~/storage/shared/Porno` |
| Arch e derivados | `pacman` | |
| Debian, Ubuntu e derivados | `apt` + `pipx` | Streamlink atual instalado via `pipx` |
| Fedora | `dnf` | Usa `ffmpeg-free` se o ffmpeg não estiver instalado |
| Windows 10 e 11 | `winget` | Versão em PowerShell, sem WSL. Veja [windows/README.md](windows/README.md) |

## Instalação

### Instalador automático (recomendado)

O `install.sh` é interativo. Por isso, baixe o arquivo e execute-o, em vez de usar `curl | sh`:

```bash
curl -fsSL https://raw.githubusercontent.com/dudu-martins/lives-recorder/main/install.sh -o install.sh
sh install.sh
```

Ou clone o repositório:

```bash
git clone https://github.com/dudu-martins/lives-recorder.git
cd lives-recorder
sh install.sh
```

No Termux, instale antes o `curl` ou o `git` (`pkg install curl git`). A instalação das dependências no Termux pode demorar, principalmente se o `lxml` precisar ser compilado.

O instalador pergunta:

1. Onde instalar o `lives`.
2. Onde instalar o `livesfix`.
3. A pasta base dos downloads (o instalador grava esse caminho dentro dos dois scripts).
4. A pasta dos plugins do Streamlink. Ele mostra o padrão do seu sistema; é só apertar ENTER para usá-lo.
5. Se deseja instalar a função `livesdown`.

Execute `sh install.sh --no-deps` para pular a instalação de pacotes.

### Pasta de plugins e configuração do Streamlink

| Sistema | Pasta padrão dos plugins | Config do Streamlink |
|---|---|---|
| Linux (Arch, Debian/Ubuntu, Fedora) | `~/.local/share/streamlink/plugins` (ou `$XDG_DATA_HOME/streamlink/plugins`) | Não é necessário: o Streamlink já carrega essa pasta |
| Termux | `~/.config/streamlink/plugins` | O instalador cria `~/.config/streamlink/config` com `plugin-dir=` apontando para ela |
| Windows | `%APPDATA%\streamlink\plugins` | Não é necessário se você usar a pasta padrão; o instalador cria o config apenas se você escolher outra pasta |

Se você informar outra pasta, em qualquer sistema, o instalador cria os plugins nela e grava `plugin-dir=<pasta>` no config do Streamlink. Se esse arquivo já existir, uma linha nova é adicionada e a versão anterior é salva como `config.bak`. No final, o instalador confere se o Streamlink listou os plugins.

### Plugin do Stripchat

O plugin do Stripchat é mantido por terceiros ([nbtu/Streamlink-Stripchat-Plugin](https://github.com/nbtu/Streamlink-Stripchat-Plugin), licença MIT) e muda com frequência. Por isso o instalador procura o plugin nesta ordem:

1. A versão mais recente, baixada do repositório do autor.
2. A cópia de reserva em `streamlink-plugins/stripchat.py`, se você clonou este repositório.
3. A mesma cópia de reserva, baixada deste repositório.

A cópia de reserva pode ficar desatualizada. Se o Stripchat parar de funcionar, baixe a versão atual do autor. O aviso de licença está em `streamlink-plugins/LICENSE-stripchat`.

O instalador também:

- cria cópias `.bak` de arquivos que já existirem;
- adiciona o `livesdown.sh` ao `~/.bashrc`, se ele ainda não o carregar;
- avisa se encontrar o `stct.sh` antigo em `~/.bash_functions`;
- recusa instalar executáveis em pastas carregadas com `source` (`bash_functions`).

### Instalação manual

```bash
# dependências (exemplo para Termux; o Streamlink vem do pip)
pkg install python python-pip python-lxml ffmpeg curl
pip install streamlink
termux-setup-storage

# scripts
cp bin/lives bin/livesfix $PREFIX/bin/
chmod +x $PREFIX/bin/lives $PREFIX/bin/livesfix

# plugins no Termux (pasta + config apontando para ela)
mkdir -p ~/.config/streamlink/plugins
cp streamlink-plugins/*.py ~/.config/streamlink/plugins/
echo "plugin-dir=$HOME/.config/streamlink/plugins" >> ~/.config/streamlink/config

# livesdown (opcional)
mkdir -p ~/.bash_functions
cp bash_functions/livesdown.sh ~/.bash_functions/
echo 'source ~/.bash_functions/livesdown.sh' >> ~/.bashrc
```

No Linux, copie os plugins para `~/.local/share/streamlink/plugins/`; nesse caso não precisa de config.

Na instalação manual, substitua `__BASE_DIR__` pela pasta de downloads que você quiser, no `lives` e no `livesfix`. Por exemplo:

```bash
sed -i 's|__BASE_DIR__|/caminho/da/pasta|g' $PREFIX/bin/lives $PREFIX/bin/livesfix
```

O comando `cp streamlink-plugins/*.py` já inclui a cópia de reserva do plugin do Stripchat.

### Verificação

```bash
streamlink --plugins | grep -i -E 'chaturbate|cam4|stripchat'
```

## Uso

### `lives`

```bash
lives <link|usuario|prefixo:usuario> [qualidade]
```

| Entrada | Site |
|---|---|
| `lives https://chaturbate.com/usuario/` | Chaturbate |
| `lives cb:usuario` | Chaturbate |
| `lives cam4:usuario` | Cam4 |
| `lives sc:usuario` | Stripchat |
| `lives usuario` | Stripchat (padrão) |

A qualidade é opcional e o padrão é `best`. Para listar as qualidades de uma sala, rode `streamlink URL`.

### `livesdown`

```bash
livesdown cb:usuario
```

Repete o `lives` quando a gravação termina ou a sala está offline. A espera entre tentativas começa em 5 segundos e dobra a cada falha rápida (até 120 segundos). Volta a 5 segundos quando uma gravação dura 60 segundos ou mais. Pare com Ctrl+C.

> Este comando se chamava `stct` em versões anteriores.

### `livesfix`

```bash
livesfix                      # varre a pasta base de downloads
livesfix /caminho/pasta       # só uma pasta
livesfix /caminho/arquivo.ts  # um arquivo
```

Só processa arquivos `.ts`; qualquer outro tipo (como `.mp4`) é ignorado e nunca é apagado. Pula arquivos cujo MKV já existe e remove TS vazios.

## Como funciona

Os arquivos são salvos assim:

```text
<pasta base>/<Site>/<usuario>/d-AAAAMMDD-HHMMSS-PID.mkv
```

O final `PID` é o número do processo e evita colisão entre gravações iniciadas no mesmo segundo.

- Um Ctrl+C durante a gravação para só o Streamlink; o script segue para a conversão.
- Um segundo Ctrl+C durante a conversão a interrompe: o MKV incompleto é removido e o TS é mantido (use o `livesfix` depois).
- O loop do `livesdown` só recomeça depois que o `lives` termina por completo (gravação, conversão e limpeza).

## Estrutura do repositório

```text
.
├── install.sh                      # instalador interativo (Termux e Linux)
├── bin/
│   ├── lives                       # gravação + conversão para MKV
│   └── livesfix                    # converte TS pendentes
├── bash_functions/
│   └── livesdown.sh                # loop com backoff
├── windows/
│   ├── install.ps1                 # instalador do Windows (PowerShell)
│   ├── lives.ps1                   # gravação + conversão para MKV
│   ├── livesfix.ps1                # converte TS pendentes
│   ├── livesdown.ps1               # loop com backoff
│   └── README.md                   # instalação e uso no Windows
└── streamlink-plugins/
    ├── chaturbate.py               # plugin portado para Streamlink 8.x
    ├── cam4.py                     # plugin portado para Streamlink 8.x
    ├── stripchat.py                # cópia de reserva (nbtu, MIT)
    └── LICENSE-stripchat           # licença do plugin do Stripchat
```

## Solução de problemas

| Sintoma | Causa provável | O que fazer |
|---|---|---|
| `Unable to locate package streamlink` (Termux) | O pacote não existe no `pkg` | Use `pip install streamlink` (o instalador atual já faz isso) |
| Erro ao compilar o `lxml` no `pip` (Termux) | Falta o pacote pronto ou as ferramentas de compilação | Rode `pkg install python-lxml` ou `pkg install clang libxml2 libxslt` |
| `No plugin can handle URL` | Plugin ausente ou antigo | Confira a pasta de plugins e, se ela não for a padrão do sistema, o `plugin-dir` no config do Streamlink |
| O Stripchat não grava mais | A cópia de reserva do plugin ficou antiga | Baixe a versão atual do [repositório do autor](https://github.com/nbtu/Streamlink-Stripchat-Plugin) e substitua o `stripchat.py` |
| O Streamlink inteiro dá erro ao iniciar | Plugin incompatível na pasta | Mova o plugin para fora da pasta e teste de novo |
| HTTP 429 | Limite de requisições | Aguarde e aumente o intervalo |
| HTTP 403 | Bloqueio do IP ou do cliente | Teste outra rede ou espere; atualize o Streamlink e o plugin |
| Falha ao criar a pasta de downloads | Sem acesso ao armazenamento (Termux) | Rode `termux-setup-storage` |
| `cannot overwrite existing file` | Opção `noclobber` do bash | Use `>\|` em vez de `>` |
| `livesdown: command not found` | Função não carregada | Rode `source ~/.bash_functions/livesdown.sh` |

Os plugins dependem das APIs dos sites e podem parar de funcionar quando elas mudarem.

Não coloque scripts executáveis na pasta carregada com `source` (por exemplo `~/.bash_functions`): isso pode travar a inicialização do shell.

## Aviso legal

Este é um projeto independente, sem afiliação com o Streamlink, o ffmpeg ou os sites citados.

Use esta ferramenta apenas para gravar conteúdo que você tem direito de gravar. Respeite os termos de uso de cada site, os direitos autorais e a privacidade das pessoas envolvidas, e cumpra a legislação do seu país. Não redistribua gravações. Os autores não se responsabilizam pelo uso indevido. O uso é restrito a maiores de 18 anos.

## Créditos

- [Streamlink](https://streamlink.github.io/) e [ffmpeg](https://ffmpeg.org/).
- Plugin do Stripchat: [nbtu/Streamlink-Stripchat-Plugin](https://github.com/nbtu/Streamlink-Stripchat-Plugin), Copyright (c) 2026 nbtu, licença MIT. A cópia de reserva em `streamlink-plugins/stripchat.py` é igual à do repositório do autor no commit `4d678f3`, e a licença está em `streamlink-plugins/LICENSE-stripchat`.
- Os plugins do Chaturbate e do Cam4 são portagens para o Streamlink 8.x de plugins comunitários antigos.
- Desenvolvido por Dudu Martins, com co-autoria do Perplexity.
