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

- Base OTA V1.10.4: SHA-256 `aa184f92a9fd28ae8da300cc57ce4b889c669c0faf0c76d917e77c9e1cb46eac`.
- Candidato V1.10.5: commit `b4a3703b1f84aaccbd8f11af0b790719f859aa8e`; SHA-256 `a140fdb786dc6634543bcc0dcfdec9e390ec94969eef1893bc67dbf44c46e0e3`.
- Solicitação: [issue #55](https://github.com/cleitonguedes88-wq/kindle-smart-display/issues/55).
- Execução de assinatura: [GitHub Actions nº 25](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/50862379551).
- Estado observado em 21/12/2026: proprietário aprovou a assinatura, workflow remoto concluído com sucesso; [PR #56](https://github.com/cleitonguedes88-wq/kindle-smart-display/pull/56) integrado após [6/6 verificações](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/50863731371). Commit main `95654ee93c58c75acbe1c7b3fea775cef97b6cdd`. A versão 1.10.5 está disponível no canal OTA. O proprietário confirmou o funcionamento no Kindle em 21/12/2026 após a orientação de testar Ligar todas/Desligar todas com a Cabeceira indisponível.
- A assinatura e a integração OTA foram concluídas. A validação física foi confirmada pelo proprietário; documentação segue em PR próprio, sem mudar o conteúdo OTA.

## Iluminação — prioridade atual

**Bug relatado:** ao tocar em Ligar todas, a Cabeceira sem energia fica indisponível e impedia o comando às fitas Mesa e Parede. O código anterior exigia que as três respondessem antes de escrever.

**Correção preparada na V1.10.5:** tratar cada fita independentemente, priorizar as disponíveis sem ignorar as demais, validar identidade antes da escrita, confirmar o estado real e continuar diante de falha individual. Aplica-se a Ligar todas e Desligar todas. Sem reenvio automático. Cancelamento global se a operação perder condições de segurança. A consulta periódica somente de leitura não deve impedir a ação coletiva.

**Teste local:** 13 suítes passaram, incluindo as regressões da correção, consultas e cancelamento. Quatro testes históricos falharam também na base V1.10.4 (paridade visual das versões antigas e testes obsoletos de geometria/versão do relógio); não são novos erros introduzidos por esta correção. Manter essas pendências para revisão. O proprietário confirmou o funcionamento no Kindle; não há relato individual adicional sobre cada cenário de teste.

**Critérios de aprovação física:**
- Cabeceira indisponível: Ligar todas deve ligar Mesa e Parede, sem abortar por causa da Cabeceira.
- Desligar todas deve desligar as disponíveis apesar da Cabeceira indisponível.
- Se todas estiverem disponíveis, as três devem responder nos dois sentidos.
- Estados das fitas devem refletir leitura real; indisponível não deve aparecer como ligada/desligada sem confirmação. Conferir a atualização automática após a interação.

**Refino visual aprovado em prévia, ainda não implementado:** na tela Clássica de Iluminação, alinhar horizontalmente a borda superior E inferior dos quatro cartões de Cenas com o cartão Parede, de acordo com as duas marcações enviadas pelo proprietário. Não mudar o conceito dos cartões, disposição ou layout aprovado. Aplicar separadamente após validar o bug.

## Ordem das próximas etapas

1. Concluído: proprietário aprovou a assinatura remota da V1.10.5 no GitHub.
2. Concluído: assinatura, PR #56, 6/6 checks e integração protegida, manifesto OTA conferido.
3. Concluído: proprietário confirmou o funcionamento da V1.10.5 no Kindle em 21/12/2026.
4. Integrar documentação e teste de regressão em PR separado, sem modificar o pacote OTA.
5. Implementar os alinhamentos visuais já aprovados da Iluminação; validar no Kindle pelo mesmo OTA.
6. Revisar as demais telas Clássicas, uma por vez: Clima diário, Clima semanal, Cenas, Painel oculto/Configurações e Preferências conforme existirem no código atual. Confirmar o que foi aprovado antes de mexer.
7. Somente depois do refinamento das telas existentes avançar nas novas funcionalidades, mediante decisão do proprietário.

## Registro de decisões (21/12/2026)

- Relógio V1.10.4 aprovado visualmente.
- Meta definida: refinar todas as telas Clássicas antes de adicionar funcionalidades.
- Iluminação: bordas superiores e inferiores das cenas devem alinhar com a Parede; correção de comportamento coletivo tem prioridade.
- Reafirmado: OTA sempre prioritário, por automação remota com aprovação no GitHub; WinSCP só para emergência.
- Aprovado pelo proprietário: criar diretrizes permanentes e registro de continuidade para evitar perda de decisões entre conversas.

- V1.10.5: funcionamento confirmado pelo proprietário após atualização OTA; priorizar agora os alinhamentos visuais aprovados da Iluminação.
