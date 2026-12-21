# Registro de continuidade — Kindle Smart Display

**Atualizado em:** 21/12/2026, horário de Brasília.  
**Diretrizes operacionais:** [AGENTS.md](AGENTS.md).

Este registro não substitui a verificação da versão instalada no Kindle e do manifesto atual no GitHub. Atualizar após cada aprovação, instalação, falha relevante ou mudança de escopo.

## Base técnica e decisões permanentes

- Hardware: Kindle Paperwhite 2 (6ª geração), firmware 5.12.2.2; jailbreak WinterBreak2; KOReader; plugin `digitalclock.koplugin`.
- Projeto voltado ao uso pessoal como Smart Display, em modo paisagem. Uso contínuo no carregador; autonomia não é prioridade.
- Identidade visual do tema Clássico: limpa, delicada, monocromática, coerente com e-ink, alinhamentos e hierarquia tipográfica. Telas existentes devem ser refinadas antes de novas adições.
- OTA convencional com assinatura remota protegida é o fluxo padrão para TODAS as atualizações. Proprietário aprova no GitHub e testa no Kindle. WinSCP apenas emergência; não usar USB. Não criar GitHub Releases.
- A conexão Wi-Fi via SSH/SFTP e a recuperação emergencial assinada já foram validadas. Esta alternativa não é a rotina de atualizações.

## Versões e estado verificado

| Versão | Sequência | Estado |
|---|---:|---|
| V1.10.4 | 38 | Instalada no Kindle e confirmada nas configurações; busca OTA retornou que já estava atualizada. Integrada a main (PR #54). Visual do relógio aprovado pelo proprietário. |
| V1.10.5 | 39 | Assinatura remota aprovada pelo proprietário e concluída; **6/6 verificações obrigatórias do GitHub aprovadas**; PR #56 integrado a main. Manifesto, payload e assinatura conferidos no canal OTA. Instalação e funcionamento confirmados pelo proprietário em 21/12/2026. |
| V1.10.6 | 40 | PR #60 integrado após 6/6 verificações. Proprietário rejeitou a fidelidade visual do layout: alinhamento isolado não implementou toda a prévia aprovada. |
| V1.10.7 | 41 | Prévia do painter Lua aprovada pelo proprietário; assinatura remota protegida concluída, 6/6 verificações aprovadas, PR #62 integrado. Manifesto, payload e assinatura conferidos no canal OTA. Instalação confirmada pelo registro fotográfico do proprietário; contraste da tela física rejeitado (muito claro). |
| V1.10.8 | 42 | Correção de contraste aprovada em prévia, assinatura protegida aprovada pelo proprietário; 6/6 verificações aprovadas; PR #65 integrado. Manifesto, payload e assinatura conferidos em main. Iluminação aprovada pelo proprietário em 21/12/2026. |
| V1.10.9 | 43 | Terceira prévia aprovada pelo proprietário; assinatura remota protegida concluída, 6/6 verificações, PR #71 integrado. Manifesto, payload e assinatura OTA conferidos em main. Proprietário informou conclusão da instalação e autorizou seguir à próxima tela; não foi apresentada fotografia ou confirmação isolada da seta/intervalo. |
| V1.10.10 | 44 | Prévia aprovada, assinatura RSA remota e verificação local concluídas; PR #75 integrado com 6/6 checks. Manifesto, assinatura e payload em main conferidos. Instalação e validação física confirmadas pelo proprietário em 21/12/2026 ("Esta certo"). |

- Base OTA V1.10.4: SHA-256 `aa184f92a9fd28ae8da300cc57ce4b889c669c0faf0c76d917e77c9e1cb46eac`.
- Candidato V1.10.5: commit `b4a3703b1f84aaccbd8f11af0b790719f859aa8e`; SHA-256 `a140fdb786dc6634543bcc0dcfdec9e390ec94969eef1893bc67dbf44c46e0e3`.
- Solicitação: [issue #55](https://github.com/cleitonguedes88-wq/kindle-smart-display/issues/55).
- Execução de assinatura: [GitHub Actions nº 25](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/50862379551).
- Estado observado em 21/12/2026: proprietário aprovou a assinatura, workflow remoto concluído com sucesso; [PR #56](https://github.com/cleitonguedes88-wq/kindle-smart-display/pull/56) integrado após [6/6 verificações](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/50863731371). Commit main `95654ee93c58c75acbe1c7b3fea775cef97b6cdd`. A versão 1.10.5 está disponível no canal OTA. O proprietário confirmou o funcionamento no Kindle em 21/12/2026 após a orientação de testar Ligar todas/Desligar todas com a Cabeceira indisponível.
- A assinatura e a integração OTA foram concluídas. A validação física foi confirmada pelo proprietário; documentação segue em PR próprio, sem mudar o conteúdo OTA.

## Iluminação — aprovada

**Bug relatado:** ao tocar em Ligar todas, a Cabeceira sem energia fica indisponível e impedia o comando às fitas Mesa e Parede. O código anterior exigia que as três respondessem antes de escrever.

**Correção preparada na V1.10.5:** tratar cada fita independentemente, priorizar as disponíveis sem ignorar as demais, validar identidade antes da escrita, confirmar o estado real e continuar diante de falha individual. Aplica-se a Ligar todas e Desligar todas. Sem reenvio automático. Cancelamento global se a operação perder condições de segurança. A consulta periódica somente de leitura não deve impedir a ação coletiva.

**Teste local:** 13 suítes passaram, incluindo as regressões da correção, consultas e cancelamento. Quatro testes históricos falharam também na base V1.10.4 (paridade visual das versões antigas e testes obsoletos de geometria/versão do relógio); não são novos erros introduzidos por esta correção. Manter essas pendências para revisão. O proprietário confirmou o funcionamento no Kindle; não há relato individual adicional sobre cada cenário de teste.

**Critérios de aprovação física:**
- Cabeceira indisponível: Ligar todas deve ligar Mesa e Parede, sem abortar por causa da Cabeceira.
- Desligar todas deve desligar as disponíveis apesar da Cabeceira indisponível.
- Se todas estiverem disponíveis, as três devem responder nos dois sentidos.
- Estados das fitas devem refletir leitura real; indisponível não deve aparecer como ligada/desligada sem confirmação. Conferir a atualização automática após a interação.

**Refino visual da Iluminação:** V1.10.6 implementou apenas o alinhamento de Cenas e foi rejeitada visualmente pelo proprietário. A última imagem de referência (21/12/2026) é definitiva: contornos finos sem preenchimento de todos os cartões, duas colunas com margens externas iguais, botões coletivos mais altos, ícones pequenos, tipografia delicada, bordas superiores e inferiores das quatro cenas alinhadas ao cartão Parede, rodapé limpo e detalhe de cinza discreto. A V1.10.7 implementou o layout completo, não somente o alinhamento. Preview renderizado a partir do painter Lua com fonte substituta URW Gothic aprovado pelo proprietário. Não confundir prévia com validação física.

Na grade 1024×758, a geometria aprovada é `device={x=27,y=248,w=436,h=122,step=139}`, `scene={x=504,y=526,w=115,step=126,h=122}`, grupo à direita x=504/757 e y=248, h=166. Alterações restritas à Iluminação Clássica; Editorial e demais páginas preservados. Áreas de toque e repintura regional acompanham a geometria. Suítes locais de sintaxe, grupo, consultas e regressão visual/toque passaram em quatro resoluções; quatro testes históricos continuam pendentes (duas referências visuais antigas e dois testes obsoletos do relógio).

- V1.10.6: [PR #60](https://github.com/cleitonguedes88-wq/kindle-smart-display/pull/60), commit `3b9a3689c1f016301919b4cc86f05874a3635b87`, SHA-256 `9049337aa8e9e9cc8b90be1eb9d341ce8ca62e5cfb8b058529ae292fcb8b0317`.
- V1.10.7: [solicitação #61](https://github.com/cleitonguedes88-wq/kindle-smart-display/issues/61), [assinatura](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/50868502205), [PR #62](https://github.com/cleitonguedes88-wq/kindle-smart-display/pull/62), [6/6 checks](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/50868929289), commit `50a1cdc710148c665dbfa6212a2a35ecf5e37cf1`, SHA-256 `6bfc7a4f020fab1651ee298f47ea21218c9f1988db9fce402615f8af619f85a3`.

**Contraste físico — V1.10.8:** a fotografia da V1.10.7 no Kindle mostrou legibilidade insuficiente, apesar de geometria alinhada. O proprietário aprovou o comparativo gerado pelo painter Lua (URW Gothic substituta). Reforço restrito à Iluminação Clássica: textos principais em preto com peso maior, status legível, ícones escuros, contornos de 2 px e divisórias mais definidas. A geometria externa, áreas de toque, repintura regional, arte discreta, controles e demais telas permanecem iguais. O botão indisponível continua distinguível por cinza. A aprovação da prévia não equivale a aprovação física; em 21/12/2026 o proprietário aprovou a janela após a atualização V1.10.8.

- V1.10.8: candidato `75c08c88715b75c53dff76381495eca2e15dce8f`, SHA-256 `362880a56ee20504963546a05905c3e3fa59d69058b916a930eb91f044d9fad0`, [solicitação #64](https://github.com/cleitonguedes88-wq/kindle-smart-display/issues/64), [assinatura remota](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/50870668354), [PR #65](https://github.com/cleitonguedes88-wq/kindle-smart-display/pull/65), [6/6 checks](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/50871050332), commit main `575e230b584d3bd23b90f36fd9cf3b5a1f8d5fdb`. Manifesto OTA sequência 42, 296884 bytes, base V1.10.7. Assinatura validada pelo workflow e integridade OTA aprovada no CI; blobs de manifesto, assinatura e payload em main conferidos com branch assinada.
- Testes locais: sintaxe, contraste/geometria em quatro resoluções, toque, regiões de repintura, temas/telas não afetados e regressões de controle coletivo e consulta passaram. Cinco testes históricos falharam também na base V1.10.7: test_v1101_editorial, test_v1103_visual_parity, test_v1106_classic_lighting (geometria obsoleta), test_v172_clock_mask e test_v173_clock_layout. Nenhuma nova falha identificada. O teste local específico de contraste ainda precisa ser integrado de forma independente, junto à manutenção das referências históricas.

## Clima do dia — concluído para continuidade

Solicitação do proprietário em 21/12/2026: aplicar à tela Clássica de clima diário a identidade visual e o contraste aprovados nas telas anteriores, e acrescentar atualização manual sem remover a automática.

Primeira prévia V1.10.9, renderizada do painter Lua, foi considerada excessivamente informativa pelo proprietário. Em 21/12/2026 solicitou que a tela fique mais clean e preserve o padrão das outras janelas.

Segunda prévia V1.10.9 preparada localmente (SHA-256 `9f58e47f199e201a0b0393d54aeed5dfd2efa4c9f5100a52367e4bacfbb21bc9`), ainda não aprovada nem publicada. Layout clássico simplificado: um cartão contínuo com temperatura atual, condição, máxima e mínima; um segundo cartão contínuo com até oito horários do dia, sem molduras individuais, mantendo espaçamentos e contraste aprovados. Retirar da apresentação Clássica diária sensação térmica, umidade, vento e horários do sol, mas conservar dados, lógica de brilho e tema Editorial. Botão Atualizar clima reutiliza o worker existente em segundo plano, sem consultas simultâneas; preserva intervalo automático da preferência; dados anteriores continuam visíveis em falhas com indicação de estado; rodapé informa última atualização. Testes locais de sintaxe, geometria e estados em quatro resoluções, toques, paridade das demais telas, atualização manual/automática, falhas e cancelamento, atualização temporizada e controle coletivo passaram. Prévia local com fonte substituta URW Gothic, dados ilustrativos; validação física no Kindle pendente.

Terceira prévia V1.10.9: a pedido do proprietário, remover o botão de atualização superior e manter apenas a seta sem contorno no rodapé, imediatamente antes de Auto · 30 min, conforme anotação visual. Área de toque invisível de 55×56 na grade 1024×758; ícone centralizado em (842,5; 710), estado ocupado indicado discretamente. O restante da janela permanece igual à segunda prévia, inclusive cartões comparados pixel a pixel. Horário da última atualização, intervalo automático, feedback de falha e ação manual preservados. SHA-256 local `6d106a34cbdfc5b6870d23294da042ee06ffce7a07fd3ee00b13c5947682cf11`. Testes locais de geometria, toque em quatro resoluções (inclusive área antiga inativa), paridade de outras telas, worker manual/automático, sintaxe e regressões relevantes passaram. Prévia visual aprovada pelo proprietário em 21/12/2026; publicação OTA autorizada. Validação física ainda pendente.

- V1.10.9: candidato `c68d75bd83d59093ee9989c18e29d8f157d2f568`, SHA-256 `6d106a34cbdfc5b6870d23294da042ee06ffce7a07fd3ee00b13c5947682cf11`, [solicitação #70](https://github.com/cleitonguedes88-wq/kindle-smart-display/issues/70), [assinatura remota](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/50916831503), [PR #71](https://github.com/cleitonguedes88-wq/kindle-smart-display/pull/71), [6/6 checks](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/50917176527), commit main `952c8ea160855582d10de9edf1425a3f643e61d5`. Sequência OTA 43, 301704 bytes, base V1.10.8. Hashes dos blobs de manifesto, assinatura e payload em main conferidos com branch assinada. Proprietário informou "Pronto" após a instrução de instalação e, quando consultado sobre a validação e a próxima tela, autorizou seguir. O resultado individual da seta, intervalo automático e contraste não foi medido diretamente pelo agente.

## Clima semanal — aprovado

Prévia local de V1.10.10 preparada em 21/12/2026 a partir da V1.10.9 assinada, após autorização do proprietário para seguir. **Layout aprovado pelo proprietário; publicada via OTA protegido em 21/12/2026.** A previsão Clássica compartilha cabeçalho, margens, motivo discreto, contornos e rodapé da tela Clima do dia. Um cartão sem preenchimento, com sete colunas (Hoje e os próximos seis dias), datas, ícones, temperaturas máxima/mínima e probabilidade de chuva em linhas comuns. Grade 1024×758: cartão x=27, y=248, w=970, h=400; rótulos compartilhados, largura 113; seta de atualização sem moldura na mesma posição da tela diária. Dias sem dados exibem travessões. Mantém atualização automática configurada; manual em ambas as páginas usa o mesmo worker, proteção contra consulta concorrente e estados de falha/offline. O estilo Editorial e demais telas preservados (exceto número da versão). Renderização local do painter Lua com dados ilustrativos e fonte substituta URW Gothic. SHA-256 candidato local `021ba62ed27d8e5c504d9c62c1431c030e77b31b5f954535b955d843521b33c8`. Testes locais passaram: sintaxe, geometria e navegação em quatro resoluções, estados offline/ocupado/erro/sem dados, paridade visual de outras telas, worker manual/automático compartilhado, invalidação temporizada e controle coletivo. O proprietário confirmou a publicação após esclarecer que as coordenadas configuradas (`-23.55`, `-46.63`) correspondem à capital paulista, não ao estado; a localização foi preservada. A assinatura RSA-3072 foi verificada localmente com a chave pública, bem como SHA-256, tamanho e hash da base. Após a instrução de instalação e verificação do layout e da seta, o proprietário respondeu "Esta certo" em 21/12/2026. Considerar a janela aprovada e preservar a referência visual; não houve medição independente do intervalo automático.

- V1.10.10: candidato `8e3a6647175afbd7023e416ca47a4c996cf1e5a7`, SHA-256 `021ba62ed27d8e5c504d9c62c1431c030e77b31b5f954535b955d843521b33c8`, [solicitação #74](https://github.com/cleitonguedes88-wq/kindle-smart-display/issues/74), [assinatura protegida](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/50919381700), [PR #75](https://github.com/cleitonguedes88-wq/kindle-smart-display/pull/75), [6/6 checks](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/50920081001), commit main `f8ef1823718648aa84908fcc9b36929e4be0ae58`. Sequência OTA 44, 302565 bytes, base V1.10.9. Blobs de manifesto, assinatura e payload em main conferidos com branch assinada.

## Dispositivos — prioridade atual

Em 21/12/2026, proprietário autorizou refinamento da próxima janela e solicitou especificamente que Cadastrar/editar e Verificar estado fiquem em um submenu. Prévia local V1.10.11 preparada a partir da base assinada V1.10.10, ainda não publicada e aguardando aprovação visual. Tema Clássico: cabeçalho, motivo discreto, margens e rodapé seguem clima semanal; cartão único do notebook sem preenchimento com nome, pictograma, estado e comando Ligar. Botão Opções abre subjanela local com Cadastrar / editar, Verificar estado e Voltar; as ações usam os handlers já existentes, sem mudança no transporte Wake-on-LAN, persistência, verificação de identidade ou monitoramento automático. Aviso sobre ausência de resposta e IP opcional permanece no submenu. Geometria 1024×758: cartão x=27,y=248,w=970,h=270; botão Ligar x=746,y=284,w=218,h=198; Opções/Voltar x=800,y=175,w=197,h=52; ações x=27,y=248/381,w=970,h=117. Navegação/retorno/suspensão limpam estado do submenu. Repintura regional do status acompanha a nova posição; o tema Editorial permanece igual, assim como as demais telas aprovadas (exceto número da versão). SHA-256 local `49f5d4921e0a0955a97940cbb9d2e1a412c03615336890eb5af1019f6fed07f0`. Prévia do painter Lua, fonte substituta URW Gothic e estado ilustrativo. Testes locais passaram: sintaxe, geometria e paridade visual em quatro resoluções; toques e navegação de ambas as apresentações; submenu, cadastro e verificação; regressões de pacote UDP, validação MAC/IP, rede, rate limit, cancelamento e monitoramento sem acionamento automático; atualização temporizada, clima manual/automático e controle coletivo. Teste físico e CI após eventual autorização OTA, ainda pendentes.

**Segunda prévia V1.10.11 (21/12/2026):** proprietário solicitou mover Opções para a área marcada imediatamente à esquerda de Ligar, dentro do cartão do notebook. Botão vertical com engrenagem e rótulo, mesma altura e alinhamento de Ligar; geometria 1024×758: Opções x=640,y=284,w=90,h=198, Voltar inalterado no cabeçalho do submenu. Texto e repintura regional do estado limitados a x=255..625, sem invadir o novo botão; toque antigo no cabeçalho da tela principal deixa de acionar as opções. Submenu, demais telas, tema Editorial, monitoramento e transporte permanecem preservados. Novo SHA-256 local `219e84c31fe30e14ca9c99f8ad3bd1b5a9e163462f108e859341c6f39c68fd96`, substitui o candidato anterior ainda não publicado. Prévia renderizada diretamente do painter Lua, usando URW Gothic substituta e estado ilustrativo. Sintaxe, geometrias e áreas de toque em quatro resoluções, regressões Wake-on-LAN (incluindo repintura do estado), clima e controle coletivo passaram após adequar o teste da região à nova largura. Aguarda aprovação visual e autorização OTA; versão instalada e manifesto continuam V1.10.10/44.

**Terceira prévia V1.10.11 (21/12/2026):** proprietário rejeitou a tipografia pequena da segunda prévia e solicitou rótulo “Opção” do mesmo tamanho que “Ligar”. Ambos os rótulos agora usam tamanho 34, negrito e a mesma posição vertical; ícones 53×53 na mesma altura. Ampliar apenas o botão Opção para x=590,y=284,w=140,h=198; Ligar e submenu inalterados. Texto do notebook e região de repintura do estado limitados a x=255..575. SHA-256 local `aea3164831f4a0fe52c2f4d0e03ebdcd7c2c1eca28ebbcfd78da425b66801df1`, substitui a segunda prévia ainda não publicada. Prévia do painter Lua com fonte substituta URW Gothic. Sintaxe, testes de geometria e igualdade tipográfica em quatro resoluções, toque, transporte Wake-on-LAN, atualização temporizada, clima e grupo passaram. Aguarda aprovação visual e OTA; manifesto e instalação continuam V1.10.10/44.

**Quarta prévia V1.10.11 (21/12/2026):** proprietário solicitou retirar o rótulo Opção, estreitar o botão e melhorar a engrenagem. Botão x=640,y=284,w=90,h=198, somente engrenagem monocromática original de 8 dentes, simétrica, contorno e círculo central, resolução nativa 64×64 centralizada. Ligar, submenu e demais telas preservados. Texto do notebook e região de repintura do estado x=255..625. SHA-256 local `d8e69da633272f129a6451ea7d16e1a967254b9abc4a11f9219daa666137e715`, substitui o candidato anterior ainda não publicado. Prévia renderizada a partir do painter Lua com fonte substituta URW Gothic. Sintaxe, geometria, simetria do ícone, ausência de rótulo, toque em quatro resoluções, paridade das demais telas, Wake-on-LAN, atualização temporizada, clima e grupo passaram. Aguarda aprovação visual e autorização OTA, manifesto e instalação permanecem V1.10.10/44.

## Ordem das próximas etapas

1. Concluído: proprietário aprovou a assinatura remota da V1.10.5 no GitHub.
2. Concluído: assinatura, PR #56, 6/6 checks e integração protegida, manifesto OTA conferido.
3. Concluído: proprietário confirmou o funcionamento da V1.10.5 no Kindle em 21/12/2026.
4. Concluído: documentação e teste de regressão V1.10.5 integrados em PR separado (#58).
5. Concluído: V1.10.8 publicada pelo OTA para corrigir o contraste; proprietário aprovou a janela Iluminação em 21/12/2026.
6. Concluído para continuidade: Clima do dia (Clássico), V1.10.9 publicada, assinatura verificada e proprietário autorizou seguir; sem evidência independente dos testes físicos individuais.
7. Concluído: Clima semanal (Clássico), V1.10.10 publicada via OTA e aprovada pelo proprietário no Kindle.
8. Em andamento: Dispositivos (Clássico), prévia V1.10.11 com submenu solicitada pelo proprietário; aguardar aprovação visual antes da publicação OTA. Em seguida, Configurações e Temas. Aguardar autorização para cada alteração.
9. Somente depois do refinamento das telas existentes avançar nas novas funcionalidades, mediante decisão do proprietário.

## Registro de decisões (21/12/2026)

- Relógio V1.10.4 aprovado visualmente.
- Meta definida: refinar todas as telas Clássicas antes de adicionar funcionalidades.
- Iluminação: bordas superiores e inferiores das cenas devem alinhar com a Parede; correção de comportamento coletivo tem prioridade.
- Reafirmado: OTA sempre prioritário, por automação remota com aprovação no GitHub; WinSCP só para emergência.
- Aprovado pelo proprietário: criar diretrizes permanentes e registro de continuidade para evitar perda de decisões entre conversas.

- V1.10.5: funcionamento confirmado pelo proprietário após atualização OTA; priorizar agora os alinhamentos visuais aprovados da Iluminação.

- V1.10.7: referência visual integral corrigida e prévia do painter Lua aprovada pelo proprietário; publicação OTA efetuada. Para futuros refinamentos, renderizar prévia a partir do código candidato, comparar com a referência aprovada em toda a tela, verificar geometria e toques, e não publicar apenas uma parte das alterações aprovadas. A validação física continua necessária.

- V1.10.8: proprietário aprovou o comparativo de contraste e a assinatura remota; publicação OTA concluída. Proprietário confirmou a aprovação da janela Iluminação após a instalação. Manter as dimensões e o contraste aprovados como referência das demais telas.

- Próxima tela: Clima do dia. Proprietário solicitou botão de atualização manual com atualização automática mantida. Terceira prévia aprovada e publicada V1.10.9; proprietário informou conclusão e autorizou continuidade.
- Clima semanal: layout aprovado, localização da capital preservada; V1.10.10 assinada e publicada via OTA, confirmação física recebida do proprietário.

- Dispositivos: proprietário solicitou cadastro/edição e verificação de estado em submenu; quarta prévia mantém apenas uma engrenagem centralizada no botão estreito à esquerda de Ligar. Aguardando aprovação visual.
