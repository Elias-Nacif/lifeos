# Instalação e compilação no Windows — passo a passo

## Caminho mais curto: instalador pronto (GitHub, sem instalar nada)

Se você quer só o **LifeOS-Setup.exe**, sem instalar Flutter nem Visual
Studio:

1. Crie uma conta gratuita em <https://github.com> (se ainda não tiver).
2. Crie um repositório **privado** chamado `lifeos` e envie esta pasta para
   ele (o jeito mais fácil: no Claude, conecte o GitHub em Configurações →
   Conectores e peça para ele fazer isso).
3. O GitHub compila sozinho (aba **Actions** → "Compilar LifeOS para
   Windows", ~15 min), roda todos os testes e gera dois downloads:
   * **LifeOS-Setup** — o instalador `.exe`;
   * **LifeOS-portatil** — a pasta do app, sem instalar.
4. Baixe o `LifeOS-Setup`, extraia o `.zip` e dê dois cliques no `.exe`.
   O Windows pode mostrar "O Windows protegeu o computador" porque o
   instalador não tem assinatura digital paga: clique em **Mais
   informações → Executar assim mesmo**.

O resto deste guia é para compilar no **seu** computador.

Siga na ordem. Cada passo diz o que digitar e o que você deve ver. Os comandos
são para o **PowerShell** (menu Iniciar → digite "PowerShell" → Enter).

> Os comandos `flutter` e `dart` são arquivos `.bat`, então **não** são
> afetados pelo bloqueio de scripts do PowerShell (aquele que bloqueava o
> `npm.ps1`).

---

## Parte 1 — Preparar o computador (só uma vez)

### 1.1 Git
1. Baixe em <https://git-scm.com/download/win> e instale com as opções padrão.
2. Feche e reabra o PowerShell e confira:
   ```powershell
   git --version
   ```
   Deve aparecer algo como `git version 2.xx`.

### 1.2 Visual Studio 2022 (compilador C++ do Windows)
O Flutter precisa dele para gerar o `.exe`. **Não** é o VS Code.
1. Baixe o **Visual Studio 2022 Community** em
   <https://visualstudio.microsoft.com/pt-br/downloads/>.
2. No instalador, marque a carga de trabalho
   **"Desenvolvimento para desktop com C++"** e instale (é grande, ~8 GB).

### 1.3 Flutter
1. Abra <https://docs.flutter.dev/get-started/install/windows/desktop> e
   baixe o **Flutter SDK** (arquivo `.zip`, canal *stable*, versão 3.35 ou mais
   nova).
2. Extraia para `C:\src\flutter` (crie a pasta `C:\src`). Evite pastas com
   espaços ou acentos e evite `C:\Program Files`.
3. Adicione `C:\src\flutter\bin` ao PATH:
   menu Iniciar → "variáveis de ambiente" → **Editar as variáveis de ambiente
   para sua conta** → selecione `Path` → **Editar** → **Novo** →
   `C:\src\flutter\bin` → OK em todas as janelas.
4. **Feche e reabra** o PowerShell e rode:
   ```powershell
   flutter --version
   flutter config --enable-windows-desktop
   flutter doctor
   ```
   No `flutter doctor`, as linhas **Flutter** e **Visual Studio** devem estar
   com ✓. Avisos sobre Android/Chrome podem ser ignorados por enquanto.

### 1.4 Modo de desenvolvedor do Windows
Plugins do Flutter usam links simbólicos. Rode:
```powershell
start ms-settings:developers
```
e ative **Modo de desenvolvedor**.

---

## Parte 2 — Preparar o projeto (só uma vez)

1. Extraia o ZIP do LifeOS, por exemplo em `C:\src\lifeos`.
2. Entre na pasta:
   ```powershell
   cd C:\src\lifeos
   ```
3. Gere a pasta do executável Windows (o ZIP traz só o código; esse comando
   cria `windows\` sem apagar nada do que já existe):
   ```powershell
   flutter create --platforms=windows --org br.com.lifeos .
   ```
   (o ponto final faz parte do comando)
4. Baixe as dependências:
   ```powershell
   flutter pub get
   ```
5. Gere o código do banco de dados (Drift):
   ```powershell
   dart run build_runner build --delete-conflicting-outputs
   ```
   Deve terminar com `Succeeded` e criar `lib\data\database.g.dart`.
   **Repita este passo sempre que um arquivo de tabelas mudar.**

---

## Parte 3 — Rodar em modo de desenvolvimento

```powershell
flutter run -d windows
```
A primeira compilação demora alguns minutos. Com o app aberto, no PowerShell:
`r` recarrega o código, `q` fecha.

---

## Parte 4 — Rodar os testes

### 4.1 Núcleo de domínio (rápido, sem Flutter)
```powershell
cd C:\src\lifeos\packages\lifeos_core
dart pub get
dart test
cd C:\src\lifeos
```
Deve terminar com `All tests passed!`.

### 4.2 Testes do app (banco + planejador + calendário)
```powershell
flutter test
```
Se aparecer um erro dizendo que não encontrou **`sqlite3.dll`** (acontece em
algumas versões do pacote `sqlite3` só durante os testes):
1. Em <https://www.sqlite.org/download.html>, baixe
   **"Precompiled Binaries for Windows" → sqlite-dll-win-x64-…zip**.
2. Extraia `sqlite3.dll` para `C:\src\lifeos` (raiz do projeto).
3. Rode `flutter test` de novo.
(O app em si não precisa disso: o SQLite já vai embutido no executável.)

### 4.3 Análise estática
```powershell
flutter analyze
```

---

## Parte 5 — Gerar o instalador (.exe) no seu computador

1. Instale o **Inno Setup 6**: <https://jrsoftware.org/isdl.php> (opções padrão).
2. Na pasta do projeto, dê dois cliques em `scripts\gerar-instalador.bat`
   (ou rode `.\scripts\gerar-instalador.bat` no PowerShell).
3. Ao terminar, a pasta `installer\Output` abre com o
   `LifeOS-Setup-1.0.0.exe`. É esse arquivo que você instala (e pode
   copiar para outro computador).

O instalador:
* instala para o seu usuário (não pede senha de administrador);
* cria atalho no menu Iniciar e, se você quiser, na área de trabalho;
* tem a opção **"Abrir o LifeOS ao iniciar o Windows"** — recomendada, porque
  os lembretes (ponto, convites, compromissos) só aparecem com o app aberto;
* **não apaga seus dados** ao desinstalar ou atualizar.

### Só a pasta do programa (sem instalador)

```powershell
flutter build windows --release
```
O executável fica em:
```
C:\src\lifeos\build\windows\x64\runner\Release\lifeos.exe
```
**Copie a pasta `Release` inteira** (o `.exe` sozinho não funciona; ele precisa
das DLLs e da pasta `data` ao lado). Pode colocá-la, por exemplo, em
`C:\Users\<você>\Apps\LifeOS` e criar um atalho do `lifeos.exe` na área de
trabalho.

---

## Onde ficam os dados

O banco fica na pasta de suporte do aplicativo do Windows (o caminho exato
aparece em **Configurações → Backup local → Banco de dados**, com o botão
**Abrir pasta**). Atualizar o app **não** apaga os dados: as migrações do
banco preservam tudo entre versões.

### Restaurar um backup (até a Etapa 6 trazer isso para a interface)
1. Feche o LifeOS.
2. Abra a pasta do banco (botão **Abrir pasta**).
3. Renomeie `lifeos.sqlite` para `lifeos.sqlite.antigo` (segurança).
4. Copie o backup desejado (`lifeos-backup-AAAAMMDD-HHMMSS.sqlite`) para essa
   pasta e renomeie-o para `lifeos.sqlite`.
5. Abra o LifeOS.

---

## Instruções para futuras compilações mobile

O domínio (`packages/lifeos_core`) e o banco (Drift) já são multiplataforma;
a navegação já se adapta a telas estreitas. Quando for a hora:
```powershell
flutter create --platforms=android,ios --org br.com.lifeos .
```
* **Android:** instalar o Android Studio (SDK) → `flutter build apk --release`.
* **iOS:** exige um Mac com Xcode (ou build em nuvem).
* Notificações: implementar `NotificationService` com
  `flutter_local_notifications` (a interface já existe em
  `lib/services/notification_service.dart`).

---

## Problemas comuns

| Sintoma | Solução |
|---|---|
| `flutter` não é reconhecido | O PATH não foi salvo ou o PowerShell não foi reaberto (1.3). |
| `Unable to find suitable Visual Studio toolchain` | Falta a carga "Desenvolvimento para desktop com C++" (1.2). |
| `Building with plugins requires symlink support` | Ative o Modo de desenvolvedor (1.4). |
| Erro mencionando `database.g.dart` ou `_$AppDatabase` | Rode o passo 2.5 (build_runner). |
| `flutter analyze` mostra erros | Copie a saída e envie para correção. |
