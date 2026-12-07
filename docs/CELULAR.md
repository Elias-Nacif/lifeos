# LifeOS no celular (Android)

O app de celular é o **mesmo LifeOS**: mesmas áreas, mesmas funções, mesmo visual
(tema, cores das áreas, ícones). Só a organização da tela muda para caber no celular.

## Instalar

1. Baixe o arquivo `LifeOS-1.1.0.apk` no celular (por exemplo, pelo WhatsApp ou Google Drive).
2. Toque no arquivo. Se o Android avisar sobre "fontes desconhecidas", toque em
   **Configurações → Permitir desta fonte** e volte.
3. Toque em **Instalar** e depois em **Abrir**.
4. Na primeira abertura, permita as **notificações**. Elas trazem os lembretes de
   compromissos, prazos, convites, oração, ponto e contas.

Atualizações futuras instalam por cima, sem apagar os dados, porque o app é sempre
assinado com a mesma chave.

## O que muda em relação ao computador

| No computador | No celular |
|---|---|
| Menu lateral com todas as áreas | Barra inferior: Visão geral, Agenda, Tarefas, Planejador e **Mais** (abre o menu com todas as áreas) |
| Agenda abre na semana | Agenda abre no **dia**; semana, mês, lista e linha do tempo continuam no seletor |
| Janelas de edição no centro da tela | Edição em **tela cheia**, com Salvar/Cancelar embaixo |
| Lembretes enquanto o app está aberto (ou na bandeja) | Lembretes **agendados no Android**: chegam mesmo com o app fechado |
| "Salvar como…" para relatórios e exportações | Menu **Compartilhar** (Drive, e-mail, WhatsApp, Arquivos…) |
| Pasta de backup escolhida por você | Backups numa pasta do app, com botão **Compartilhar** em cada um |
| Bandeja do sistema | Não existe no celular (não é necessária) |
| Botão voltar | O voltar do Android leva à Visão geral; nela, fecha o app |

## Levar os dados do computador para o celular

Os dados ficam em cada aparelho (o LifeOS funciona sem internet e sem nuvem).
Para começar o celular com os dados do computador:

1. No computador: **Configurações → Backup e restauração → Fazer backup agora**.
2. Envie o arquivo `lifeos-backup-….sqlite` para o celular (Drive, e-mail ou WhatsApp para você mesmo).
3. No celular: **Configurações → Backup e restauração → Restaurar de um arquivo…** e escolha o arquivo.
4. O app fecha. Abra de novo: os dados do computador estarão lá.

O caminho inverso (celular → computador) funciona do mesmo jeito: use **Compartilhar**
num backup do celular e restaure no computador.

**Atenção:** o que você edita em um aparelho não aparece sozinho no outro. A estrutura
para sincronizar já existe, mas a sincronização em nuvem não está ativada (decisão D45).

## Lembretes no celular

* O LifeOS agenda no Android os avisos dos **próximos 7 dias** e recalcula sozinho
  quando você abre o app, quando muda algum dado e a cada 15 minutos com o app aberto.
* Se você ficar mais de uma semana sem abrir o app, os avisos depois desse período
  só entram quando ele for aberto de novo.
* Alguns celulares (Xiaomi, Samsung, Motorola) economizam bateria fechando apps.
  Se os lembretes atrasarem, em **Configurações do Android → Apps → LifeOS → Bateria**,
  escolha **Sem restrições**.

## iPhone

O código é compatível com iOS, mas gerar o app de iPhone exige um Mac e uma conta de
desenvolvedor Apple. Por isso, por enquanto, só é gerado o app de Android.
