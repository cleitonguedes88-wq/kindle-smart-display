# Diretrizes permanentes do Kindle Smart Display

Aprovadas pelo proprietário em 21/12/2026. Este arquivo é a referência operacional para qualquer agente ou colaborador. Não substitui instruções de segurança da plataforma nem uma nova decisão explícita do proprietário.

## Consulta obrigatória antes de trabalhar

1. Leia este arquivo e `PROJECT_STATUS.md`. Se estiverem numa branch de documentação ainda não integrada, consulte essa branch.
2. Confira o manifesto OTA em `main` (`ksd-manifest.txt`), a versão efetivamente confirmada no Kindle, a sequência, o hash e se existe atualização/assinatura em andamento. Não confunda candidato, publicação e instalação física.
3. Revise o código atual e os testes associados. Não volte a etapas já concluídas por falta de contexto: procure a decisão registrada primeiro.
4. Informe apenas o plano relevante, execute o que estiver ao alcance e solicite intervenção humana somente quando indispensável (aprovação protegida, teste físico, decisão de escopo ou bloqueio comprovado).
5. Registre mudanças, resultados, pendências e decisões no `PROJECT_STATUS.md`. Mantenha o registro factual, datado e sem segredos.

## Prioridades e limites do projeto

- Projeto pessoal para Kindle Paperwhite 2 com KOReader; não é um produto destinado ao lançamento público. Não criar GitHub Releases nem divulgação pública. O repositório OTA existente tem visibilidade pública: não inserir informações privadas nele.
- Não gerar despesas adicionais. Não ativar serviços pagos ou usar créditos pagos sem autorização explícita.
- Prioridade atual (22/12/2026): executar o [plano de aperfeiçoamento V2.0](PROJECT_STATUS.md#plano-de-aperfeiçoamento-v20) na ordem registrada, sem novas funcionalidades até concluir a validação de estabilidade. Preservar todos os layouts Clássicos e comemorativos aprovados.
- Preserve identidade visual aprovada: monocromática, minimalista, leve, alinhada, com hierarquia tipográfica e respeito às limitações da tela e-ink. Não altere telas aprovadas ou temas não envolvidos sem autorização.
- Faça prévias quando a alteração for visual; aguarde aprovação do proprietário antes de implementá-las. Separe correções de comportamento das alterações visuais quando isso facilitar testes e diagnóstico.

## Temas de datas festivas — regra permanente

- Sempre que o proprietário solicitar um tema para data comemorativa, após aprovar a prévia, registrar seu evento no calendário local do KSD (SEASONAL_THEMES), junto ao tema assinado. Ativar somente no dia comemorativo, exceto Natal (24 e 25/12); voltar ao tema habitual à meia-noite do dia seguinte, salvo outra comemoração. Datas fixas recorrentes por ano; datas móveis por resolvedor local confiável, eventos únicos com ano explícito.
- Natalino: 24–25/12, retorno 26/12. Réveillon: somente 01/01, retorno 02/01. Aniversários: somente no respectivo dia, dados cadastrados no Kindle e mantidos fora do repositório público. Manter prioridade do aniversário em coincidência de eventos e intervalo aprovado de animação de 2 s. Guardar a preferência habitual Clássico/Editorial separadamente, sem persistir temas automáticos como padrão. A prévia manual de um tema festivo vale somente no dia local corrente; uma escolha manual normal durante a festa pode interrompê-la nesse dia, voltando a valer o calendário na próxima mudança de data ou reinício.
- O calendário funciona sem internet após a instalação pelo OTA e reutiliza atualização de data/minuto e retomada, sem temporizador adicional, sem busca OTA automática, sem interferir em outras funções. Testar virada de mês/ano, reinício, retorno da suspensão, restauração de preferência, cada data e efeito fantasma dos enfeites. Manter assinatura protegida e aprovação do proprietário a cada novos temas.
 
## Atualizações: OTA como regra, não exceção

Toda atualização, experimental ou final, deve usar o OTA convencional prioritariamente, sem USB. **Não pedir ao proprietário para baixar ZIP, abrir PowerShell, executar MSYS2, assinar manualmente ou transferir por WinSCP quando a automação estiver operacional.**

Fluxo normal já estabelecido:

1. Preparar candidato a partir de `main` e da base instalada; implementar, revisar e testar localmente.
2. Criar branch candidata que altere **somente** `ksd-main.lua` e fixe o commit e SHA-256 do conteúdo.
3. Acionar o workflow `KSD - Publicacao remota protegida` por meio da issue `KSD Remote Release Request`, aberta pelo proprietário/autorização da conta conectada, com JSON estrito contendo `candidate_commit`, `payload_sha256` e `version`. Alternativamente, usar o disparo manual previsto pelo próprio workflow, quando necessário.
4. Acompanhar o job de preview. Confirmar candidato imutável, base assinada, manifesto, sequência e sintaxe. O workflow deve permanecer protegido.
5. Solicitar ao proprietário apenas a aprovação do ambiente `ksd-production` no GitHub. Não contornar aprovação, nem solicitar ou expor chaves privadas, senhas, tokens ou secrets.
6. Após a assinatura RSA remota, verificar a branch produzida e a assinatura, abrir PR protegido para `main` e aguardar **Validacao final KSD** e demais verificações requeridas. Integrar apenas conforme a autorização do proprietário e proteção da branch.
7. Depois de integrar, confirmar manifesto/payload assinados disponíveis no OTA. O proprietário toca em **Buscar atualizações** no Kindle e valida o resultado físico. Não afirmar que foi instalado antes da confirmação.
8. Manter atualizações em segundo plano com progresso, sem exigir saída do Smart Display ou reinício manual do KOReader. Não ativar busca automática: conservar o botão de busca manual.

**Atenção:** durante preview, aprovação e assinatura, não alterar `main` por outra tarefa, nem adicionar documentação à branch candidata. O workflow fixa a base e rejeita mudança de `main`. Documentação deve seguir em branch/PR separado após a integração OTA.

### Recuperação

- WinSCP via Wi-Fi é exclusivamente um caminho de emergência quando o OTA convencional realmente falhar; diagnosticar antes e comunicar o motivo.
- Mesmo na emergência, manter pacote assinado, integridade, autenticação por chave e verificação de identidade do servidor. Usar o procedimento local previamente validado; jamais relaxar segurança para contornar erro.
- Não usar USB para atualizações. Não criar pacotes assinados manualmente como fluxo de rotina.
- Se a automação falhar, investigar workflow/logs e explicar o bloqueio; não migrar silenciosamente para processo manual.

## Segurança e testes

- Preservar assinatura RSA-3072, SHA-256, verificação de base, sequência anti-downgrade, expiração, gravação segura, bloqueio simultâneo, backup de recuperação e validações existentes.
- Proteger chaves privadas, senhas e credenciais; nunca colocá-las no código, commits, manifesto, issue, logs ou conversa. Não alterar secrets, regras de proteção ou workflow de assinatura sem autorização explícita.
- Preservar controle Magic Home na rede local e validação de IP/MAC/modelo. Dispositivos indisponíveis não devem bloquear outros dispositivos em ações coletivas de ligar/desligar; confirmar estados efetivamente lidos e não reenviar automaticamente.
- Testar sintaxe Lua e executar toda a bateria `python3 tests/run_ksd_suite.py --require-luajit` (CI). Os testes históricos devem usar referências fixas de versões assinadas, enquanto os testes ativos devem sempre executar `ksd-main.lua` atual; nunca trocar o alvo atual por histórico para ocultar regressão. Manter os checks obrigatórios e não ignorar testes falhos, inclusive em modificações de tema. Testar referências novas com as mudanças visuais/comportamentais aprovadas. Comparar falhas com a base, relatar testes falhos/preexistentes e não alegar que todos passaram quando isso não ocorreu.
- Evitar bloqueio da interface, conexões não encerradas e repinturas desnecessárias na tela e-ink. Priorizar testes com dispositivos indisponíveis, mudanças de rede e cancelamento.
- Atualização não é considerada estável até a validação física do proprietário. Manter versões e testes rastreáveis.

## Manutenção deste documento

Novas decisões explícitas do proprietário devem ser registradas, preservando as anteriores que ainda se aplicam. Se houver conflito, esclarecer antes de executar; não inventar decisões ou repetir etapas já aprovadas.
