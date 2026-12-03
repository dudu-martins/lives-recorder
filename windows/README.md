# lives no Windows (PowerShell, sem WSL)

Versão nativa do `lives` para Windows 10 e 11, escrita em PowerShell. Ela usa o Streamlink e o ffmpeg para Windows e os mesmos plugins do projeto. Os scripts Bash do Termux e do Linux continuam em `bin/` e `bash_functions/`.

> **Aviso:** estes scripts ainda não foram testados em um Windows real. Se algo falhar, abra uma issue com a mensagem de erro completa.

## Instalação

No PowerShell:

```powershell
curl.exe -fsSL https://raw.githubusercontent.com/dudu-martins/lives-recorder/main/windows/install.ps1 -o install.ps1
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

Ou clone o repositório e rode `windows\install.ps1` do mesmo jeito.

O instalador pergunta:

1. Onde instalar os scripts (padrão: `%LOCALAPPDATA%\Lives\bin`, adicionada ao PATH do usuário).
2. A pasta base dos downloads (padrão: `Vídeos\Lives`).
3. A pasta dos plugins do Streamlink (padrão: `%APPDATA%\streamlink\plugins`).

Ele também:

- instala o Streamlink (`Streamlink.Streamlink`) e o ffmpeg (`Gyan.FFmpeg`) com o `winget`, se ainda não estiverem no PATH (use `-NoDeps` para pular);
- instala os plugins do Chaturbate, do Cam4 e do Stripchat (o do Stripchat segue a mesma ordem do instalador Bash: repositório do autor, depois a cópia de reserva);
- cria `%APPDATA%\streamlink\config` com `plugin-dir=` somente se você escolher outra pasta de plugins, porque a pasta padrão já é carregada pelo Streamlink;
- oferece ajustar a política de execução para `RemoteSigned` (apenas para o seu usuário), sem a qual o Windows pode bloquear os `.ps1`;
- cria cópias `.bak` de arquivos que já existirem.

Depois da instalação, **abra um novo PowerShell**.

### Instalação do Streamlink e do ffmpeg à mão

```powershell
winget install -e --id Streamlink.Streamlink
winget install -e --id Gyan.FFmpeg
```

## Uso

```powershell
lives cb:usuario                         # Chaturbate
lives cam4:usuario                       # Cam4
lives sc:usuario                         # Stripchat
lives https://chaturbate.com/usuario/    # por link
livesdown cb:usuario                     # repete com espera crescente (5 s, 10 s... até 120 s)
livesfix                                 # converte os .ts pendentes da pasta base
livesfix C:\caminho\pasta                # só uma pasta
```

Os comandos funcionam no PowerShell. No `cmd.exe`, use `powershell -File lives.ps1 ...`.

- **Ctrl+C no `lives`:** para a gravação e converte o que foi gravado. Um segundo Ctrl+C durante a conversão remove o MKV incompleto e mantém o `.ts`, para o `livesfix` converter depois.
- **`livesdown`:** a espera volta a 5 s quando uma gravação dura 60 s ou mais. Ctrl+C encerra o loop.
- **`livesfix`:** só aceita arquivos `.ts`; qualquer outro tipo é ignorado e nunca é apagado.
- **Pasta base:** a variável de ambiente `LIVES_DIR` sobrescreve a pasta gravada pelo instalador.

## Solução de problemas

| Sintoma | O que fazer |
|---|---|
| `...lives.ps1 cannot be loaded because running scripts is disabled` | Rode `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` |
| `Nao encontrei o streamlink/ffmpeg no PATH` | Abra um novo PowerShell; se persistir, confira a instalação pelo `winget` |
| `lives` não é reconhecido | Abra um novo PowerShell para atualizar o PATH, ou rode pelo caminho completo |
| O Stripchat não grava mais | Baixe o `stripchat.py` atual do [repositório do autor](https://github.com/nbtu/Streamlink-Stripchat-Plugin) para a pasta de plugins |

Os plugins dependem das APIs dos sites e podem parar de funcionar quando elas mudarem. As observações de uso responsável e a licença do plugin do Stripchat estão no README principal do projeto.
