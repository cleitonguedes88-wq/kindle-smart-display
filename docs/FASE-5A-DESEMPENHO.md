# Fase 5A — Auditoria de desempenho e energia

Data: 13/12/2026. Base: main 34e96bf3df7064215f7a9c6e8ded583d040bef12, ksd-main.lua blob 47db39ead0681261bfc0bcebd2f81cb63e2fec9c. Revisão estática de 2373 linhas (inclui linha final vazia); sem medição física e sem alteração do pacote ou atualizador.

## Comportamento atual e prioridades

- L370–392, 761–769: painel mantém suspensão automática desativada, keepalive e preventScreenSaver; necessário para o relógio ativo, custo físico desconhecido. Não remover sem validar ciclo de energia do KOReader.
- L1906–1936, 2112–2245: relógio agenda a próxima virada do minuto; nas páginas 2–4 e configurações invalida todo o painel. Mesmo na página 1, onde a região dirty é parcial, paintTo chama _paintDisplay que preenche toda a tela e inverte toda a região no modo noturno. Região de atualização do E Ink não equivale ao custo de pintura do framebuffer. Priorizar medição e preservar atualização integral quando necessário (tema, navegação, alertas, mudança de dia). Não limitar a região de pintura sem verificar a composição KOReader.
- L2049–2096: cada texto cria, mede, pode recriar e libera TextWidget. Não há prova de vazamento. Medir contagem e tempo de pintura antes de cache; limitar cache, liberar na saída e invalidar em mudanças de tema/tamanho.
- L177–214, 287–300, 1752–1799, 1816–1878: clima e alertas em subprocessos separados; polling de 1 s limitado e cancelamento no fechamento/suspensão já implementados. Previsão sem limite explícito de corpo enquanto INMET limita 4 MiB. Propor limite defensivo e tratamento de resposta truncada sem descartar cache válido. Com padrões 30 min e eco ativo, aproximadamente 48 consultas/dia a cada serviço; não são contagens medidas. Alertas sem conexão tentam a cada 60 s mesmo em eco; considerar backoff limitado e retomada após conexão, sem atrasar alertas quando rede está disponível.
- L1840, 534–541: cache persistido a cada atualização de clima bem-sucedida; avaliar coalescência sem perder previsões recentes em reinício. Não reduzir durabilidade dos ajustes nem tocar estado OTA.
- L486–496: cálculo solar repetido a cada minuto mesmo em modo manual; candidato de baixo risco: cache por ano/dia e coordenadas, preservando transições e recalculando em alteração de data.
- L1083–1120, 959–983: Magic Home consulta até três fitas sequencialmente em callbacks, porém a operação de rede em cada callback é síncrona com limite padrão de 5 s. Redesenho por leitura. Tratar em fase 5C ou experimento separado; não modificar comandos ou comportamento de cenas nesta fase.
- L2228–2229: indicador de antiguidade usa 35 min fixos, enquanto intervalo configurável inclui 60 min. Revisar sem esconder dados antigos.
- L1980–2019: cancelamento de callbacks em fechamento/suspensão e reagendamento no retorno já existentes; preservar e testar duplicatas, fronteira de minuto, meia-noite e retomada.

## Plano de experimentos

1. Criar testes e instrumentação de pintura, contagem de widgets e chamadas de rede; medir com stubs e relógio controlado, sem gravar logs continuamente no Kindle.
2. Priorizar cache solar e redução de redesenhos comprovadamente redundantes; testar tema dia/noite/auto, mudança de data, alertas, retorno automático, quatro páginas, navegação e configurações.
3. Limitar corpo meteorológico e avaliar backoff de falha de conexão; preservar alertas, cache e controles manuais.
4. Medir no aparelho, apenas com autorização específica para instalar candidato local. Comparar mesma luminosidade, Wi-Fi, página, duração e condições de carga; registrar porcentagem inicial/final e tempo de resposta. Métricas de CI são proxies, não autonomia real. Não prometer ganhos percentuais.
5. Manter versão estável e manifesto assinados intactos. Não ativar workflow de publicação nesta branch. Qualquer candidato executável precisa de testes isolados e processo de assinatura/publicação separado.

Pendências da fase anterior: remoção da regra temporária no ambiente publication-test não confirmada; riscos físicos de gravação/ativação OTA documentados; manifesto vigente expira em 11/01/2027 21h de Brasília. Nenhuma alteração operacional nesta auditoria.

## Primeiras implementações — 13/12/2026

Experimento separado em experiments/5a/ksd-main.lua, com identificação visual "5A teste". O pacote assinado permanece intacto. Commit 80a3133: cache solar por ano/dia, limite de 256 KiB para corpo meteorológico e tratamento de erros, indicador de antiguidade baseado no intervalo configurado. A primeira execução 49132268051 falhou no mock JSON; correção 786f412 passou na execução 49132454974: 28.800 avaliações solares idênticas (28.800 chamadas da fórmula reduzidas a 5), oito cenários de transporte/resposta e integridade do pacote estável. São testes de funções isoladas, não medições físicas.

Segunda alteração: cache do texto dos quatro dígitos inicializado na construção dos widgets, atualizando somente os caracteres alterados. O teste percorre 1.440 transições incluindo meia-noite, repetições, saltos de relógio e cache ausente. Previsão de 5.760 para 1.611 chamadas setText em um ciclo completo. As regiões dirty e as atualizações programadas de tela permanecem iguais: a alteração não comprova redução de refresh E Ink nem autonomia. Próxima etapa: confirmar CI e avaliar pintura, sem alterar comportamento de páginas, tema e alertas. Nenhuma publicação ou instalação.

## Pintura — terceira rodada experimental

Execução 49132615420 aprovada: 1.440 transições, setText 5.760 -> 1.611 (72,03% menos chamadas), e regressões anteriores aprovadas. Otimização seguinte: cache de offsets de cantos arredondados por raio, limitado a uma chamada de panelPainter. Mesmas operações de pintura, ordem, coordenadas e cores; sem cache de widgets, alteração de dirty regions ou redução presumida de refresh. Teste compara o traço completo de pintura em 60 cenários (quatro páginas e configurações, três tamanhos, dia/noite, com/sem dados), usando o layout do candidato e widgets simulados. Conta chamadas sqrt e confirma liberação dos widgets criados. Não representa renderização real, desempenho físico nem duração da bateria. Nenhuma instalação ou publicação.

## Rede — quarta rodada experimental

Execução 49132797627 aprovada: 60 traços de pintura equivalentes; chamadas sqrt 13.764 -> 3.000 (78,20% menos). Nenhuma medição física.

Mudança proposta e implementada apenas no candidato: quando o KOReader informa explicitamente Wi-Fi desligado ou sem conexão, a checagem de disponibilidade dos alertas passa de 60 para 120 segundos somente em modo Economia; fora dele permanece em 60. Não muda consultas INMET com conexão (30/15 min), tempo limite de subprocesso, cache ou alertas exibidos. Na reconexão automática não observada por outro evento, a próxima checagem pode demorar até 120 s (até 60 s a mais); a habilitação manual e retomada já agendam em 8 s. O teste simula os callbacks reais de agendamento, recuperação, ausência de sobreposição, suspensão, fechamento e desligamento de alertas/Wi-Fi. Não é teste de conectividade real nem garantia de entrega de alertas. O modo Economia pode ser desligado para manter a checagem de 60 s. Não há publicação nem alteração do Kindle.

## Validação técnica consolidada e protocolo físico proposto

Execução 49132969243 no commit 98a86cc concluída com sucesso. Logs confirmam regressões solares, transporte meteorológico, dígitos, pintura, agenda INMET em ambos os modos e integridade dos arquivos OTA assinados. A alteração de agenda offline em Economia aumenta a latência potencial de reconexão não observada em até 60 s. Nenhum resultado de autonomia física foi medido.

Antes de instalar qualquer candidato, medir a versão V1.3.0 atual sem mudanças: registrar carga inicial e final, horário inicial e final, brilho, Wi-Fi, modo Economia, intervalo do clima, página e eventuais interações. Usar pelo menos 6 horas contínuas sem carregamento, preferencialmente 12 horas, com carga suficiente e sem descarga profunda. Repetir nas mesmas condições se a variação da porcentagem for pequena. Não alterar preferências apenas para obter o resultado; registrar as condições atuais. Taxa indicativa = diferença em pontos percentuais / horas. Percentual de bateria não mede diretamente energia e a bateria envelhecida pode ser não linear. Comparação experimental posterior requer plano específico de instalação e retorno compatível com o estado OTA; não substituir main.lua manualmente sem procedimento, pois o atualizador verifica o hash ativo. Nenhuma instalação, assinatura, publicação ou alteração do dispositivo autorizada nesta etapa. Priorizar validação funcional e visual antes de comparar autonomia. Evitar exigir descarga profunda ou interromper alimentação durante atualização.

## Decisão do proprietário — 13/12/2026

Teste prolongado de autonomia adiado por solicitação do proprietário. A validação técnica do candidato permanece aprovada no commit 98a86cc; a validação física e o ganho real de bateria permanecem pendentes. Não instalar, assinar, publicar ou integrar o candidato à main nesta etapa. Prosseguir com estudo da Fase 5B (estabilidade e recuperação OTA), em ambiente separado.
