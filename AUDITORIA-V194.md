# KSD V1.9.4 — perfil leve e auditoria local

Base: V1.9.3 instalada; relatório físico de 19/12/2026: 46 nomes identificados, 39 instâncias carregadas, 3 habilitados sem instância e 4 não listados. Os 12 arquivos de `ksd_ota_validacao` conferidos com a referência RC1 coincidiram. Isso **não** autentica os demais arquivos presentes no dispositivo.

## Revisão de dependências

Consultados os 37 `plugins/<nome>.koplugin/main.lua` da referência oficial KOReader `v2026.07.1` e o carregador `frontend/pluginloader.lua`. Revisão de pontos de inicialização, eventos, referências cruzadas e configuração; não equivale a auditoria de todo o código transitivo ou a um hash dos arquivos no Kindle. A referência de `LuaSettings` e do fluxo normal de reinicialização foi consultada. `plugins_disabled` é a configuração nativa; o carregador consulta os flags antes de carregar o `main.lua`.

- Perfil inicial (opt-in): bookshortcuts, exporter, japanese, movetoarchive, newsdownloader, opds, qrclipboard, readtimer, vocabbuilder, wallabag. Atuam em funcionalidades de leitura, exportação, catálogos, RSS, dicionário e sincronização de artigos. Wallabag usa opcionalmente um parser de newsdownloader; ambos são candidatos. Não excluímos arquivos, bancos ou configurações desses plugins.
- Preservados: archiveviewer, calibre, cloudstorage, coverbrowser, coverimage, docsettingtweak, externalkeyboard, gestures, hotkeys, terminal, texteditor, timesync, SSH, httpinspector, keepalive, autosuspend, autostandby, autodim, autowarmth, autoturn, profiles, batterystat, systemstat, statistics, kosync, perceptionexpander, hello e todos os plugins específicos KSD. Os recursos de gerenciamento, serviço de atualização e recuperação continuam como estavam.
- AutoDim tem configuração de inatividade independente; AutoWarmth contém agendamento de iluminação, mesmo em dispositivos sem ajuste de temperatura da luz em alguns modos. A auditoria mostra se há configuração ativa sem alterá-la.
- SSH tem flags de início automático, acesso sem senha e somente chave; o arquivo PID é evidência limitada. HTTPInspector controla um socket e pode iniciar automaticamente. A auditoria consulta flags e estado local sem abrir conexões ou ler chaves. Não implica que serviços estejam alcançáveis pela rede.
- `rwxrwxrwx` observado anteriormente pode refletir montagem do volume; a nova consulta informa o tipo de sistema de arquivos de /mnt/us, sem fazer chmod ou remount.

## Segurança do perfil

A instalação OTA não altera as opções de plugins. Toque na versão nas Preferências, escolha **Ativar perfil leve**, confira a lista e confirme. Somente os dez nomes fixos, habilitados e identificados por caminho esperado e sem ambiguidade, podem mudar. Exigimos que o clock e o OTA estejam carregados e o serviço OTA esteja disponível antes de aplicar. As entradas anteriores (ausente ou false) ficam registradas junto às configurações do KOReader; entradas já desativadas e alheias não são alteradas. **Restaurar perfil anterior** desfaz somente as alterações registradas, preservando o que tiver sido reabilitado manualmente. Não há alterações em permissões, serviços de rede ou arquivos do sistema.

O perfil é preparado em memória pelas APIs nativas de configurações e aplicado na próxima inicialização normal do KOReader. A confirmação do reinício é nativa; adiá-lo mantém os plugins da sessão atual. A persistência e a restauração serão confirmadas pela auditoria física após o reinício. Os indicadores de configuração e instâncias da sessão distinguem mudanças pendentes. Se necessário, os mesmos plugins podem ser habilitados manualmente pelo gerenciador nativo do KOReader. O OTA continua sendo entregue por Wi-Fi, com assinatura e proteção anti-downgrade.

## Validação

Testes locais: sintaxe Lua, perfil (lista restrita, preservação, restauração, falha de gravação em memória simulada, entradas duplicadas, dependências de recuperação), diagnósticos e regressões de relógio, iluminação, clima, navegação, WoL. O teste histórico V1.7.2 foi executado com a fonte V1.7.2, pois seu desenho foi substituído na V1.7.3. Não se presume ganho de memória: comparar a memória residente KOReader em condições iguais antes e depois, idealmente após um reinício e período de estabilização. Avaliar o funcionamento contínuo por 24 horas. A correspondência dos 37 arquivos upstream aos arquivos efetivos do dispositivo, os módulos transitivos, configurações reais, serviços ativos e estabilidade prolongada ainda exigem verificação física.
