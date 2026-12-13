# Kindle Smart Display — Procedimento de segurança e recuperação

Status: proposta operacional da Fase 4E, sujeita à revisão do proprietário. Não autoriza publicação ou merge.

## Referência validada em 13/12/2026

- main: `bbcbd0f6f3018e2b3696df73b852eb54bcbaaaa3`.
- develop / PR #2 (rascunho): `609cdb034a3aa60c4ad1c5039d9c54a106308be8`.
- Pacote OTA do canal stable: versão 1.3.0, sequência 12.
- Simulação aprovada: [GitHub Actions, tentativa 2](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/49118934489).
- Manifesto válido até 2027-01-12 00:00 UTC (2027-01-11 21:00 em Brasília), conforme o manifesto dessa referência. Reconsultar o manifesto atual antes de qualquer operação.
- O teste não publicou atualização nem usou a chave privada de produção.

## Fluxo de desenvolvimento

1. Manter a busca OTA manual no Kindle. Não ativar instalação automática.
2. Desenvolver fora de main. Revisar o diff completo, inclusive workflows, permissões, chave pública e manifestos.
3. Exigir o check `Validacao final KSD` bem-sucedido no commit candidato; se o commit mudar, revalidar.
4. Conferir resultados de integridade, sintaxe LuaJIT, funções, segurança OTA e regressões. Simular a publicação com autorização humana no ambiente `publication-test`.
5. O proprietário revisa e autoriza separadamente qualquer integração ou publicação real. A aprovação da simulação não autoriza nenhuma das duas.
6. Não permitir bypass dos testes, force push ou exclusão de main. As regras ativas na referência são Controle-Publicacao, Protecao-Main e Validacao-Obrigatoria-KSD. O número de revisões exigidas é zero; a revisão humana permanece uma obrigação operacional, não um bloqueio independente garantido pelo GitHub.
7. Não enviar a chave privada de produção ao repositório, GitHub Actions, Codex, logs ou chat. A assinatura de produção é realizada localmente, sob controle do proprietário. Testes de assinatura usam apenas chaves descartáveis.
8. O fingerprint da chave pública confiável deve ser conferido por uma referência independente do código candidato; uma alteração conjunta do workflow e da chave não deve ser aceita automaticamente.
9. Não armazenar credenciais, endereços locais de dispositivos ou configurações pessoais nos artefatos públicos.

## Backup e recuperação

Antes de qualquer teste real ou instalação, preservar uma cópia conhecida como funcional do plugin completo (incluindo carregador, atualizador e payload, se separados), configurações locais e metadados de estado OTA. Guardar uma cópia fora do Kindle. Registrar versão, sequência e hashes, sem incluir segredos.

O caminho do plugin no KOReader é `koreader/plugins/digitalclock.koplugin/`. Confirmar os nomes reais dos arquivos do atualizador, do backup e do estado OTA na instalação antes de escrever ou restaurar qualquer arquivo. Este documento não presume que esses arquivos ou um mecanismo específico de rollback existam.

### Falha antes de instalar
Não substituir os arquivos funcionais se assinatura, hash, tamanho, formato, prazo de validade, versão ou política de sequência falharem. Registrar o motivo e manter o pacote funcional.

### Falha após instalar
1. Não repetir a instalação às cegas. Encerrar o KOReader, quando possível, e preservar logs e estado atual.
2. Identificar os arquivos de backup e o procedimento de restauração suportado pelo atualizador efetivamente instalado.
3. Se o método local não estiver disponível, conectar por USB e copiar os arquivos atuais para o computador antes de restaurar a cópia funcional verificada. Não apagar o estado OTA nem desativar a validação criptográfica.
4. Reiniciar o KOReader e validar relógio, quatro telas, clima, painel oculto, iluminação e comportamento offline.
5. Para recuperação remota, considerar uma nova publicação assinada contendo código anteriormente funcional, mas com sequência superior à maior sequência aceita pelo dispositivo e demais campos coerentes com a política do atualizador. Não republicar simplesmente um manifesto antigo nem reduzir o contador de segurança.

## Checklist de verificação no dispositivo

- [ ] Identificar o carregador/atualizador instalado e seus arquivos de estado.
- [ ] Confirmar cópia funcional independente e procedimento de restauração local.
- [ ] Confirmar comportamento com assinatura inválida, payload alterado, manifesto vencido, sequência anterior e interrupção de download, preferencialmente em ambiente isolado, sem comprometer a instalação funcional.
- [ ] Confirmar recuperação e persistência da proteção contra downgrade sem redefinir o contador.
- [ ] Confirmar funcionamento offline e busca OTA exclusivamente manual.

Existem registros de testes físicos anteriores de recuperação, mas a implementação exata do atualizador atual não foi inspecionada nesta revisão. Não declarar os itens acima aprovados sem evidência correspondente.

## Validade e publicação

Antes de publicar: conferir manifesto e assinatura do pacote exato, validade, sequência monotônica, requisitos de compatibilidade e identificação do payload/base. Renovar o manifesto, se necessário, com assinatura local e somente mediante autorização do proprietário. Não alterar os arquivos estáveis para testar a infraestrutura.

## Critério de encerramento

A revisão de documentação não substitui auditoria de segurança nem validação física. Mudanças nesta branch documental não integram o PR #2. Qualquer merge exige autorização específica posterior.

## Revisão de lacunas — 13/12/2026

A revisão dos três workflows no commit 609cdb0 e das regras ativas não identificou comandos de publicação nem permissões de escrita concedidas aos jobs. A referência estável permanece intacta. Os checks de push e pull_request (runs 49118934426 e 49118938154) têm conclusão success e o check obrigatório corresponde à integração 15368. A consulta ao SHA de merge provisório retornou zero check-runs; isso não demonstra falha dos testes no head, mas a elegibilidade final do merge deve ser conferida na interface do PR após qualquer mudança.

Pendências e critérios de aceitação:

1. **Atualizador e recuperação física:** o código do carregador/atualizador instalado não foi localizado nas branches consultadas. Os registros anteriores descrevem testes de autenticação, backup, recuperação e rejeição de repetição, mas não comprovam a proteção definitiva contra downgrade ou a recuperação em todos os pontos de interrupção. Identificar a versão efetivamente instalada, preservar backup e avaliar instalação atômica, estado persistente, perda de energia e recuperação em ambiente seguro antes de declarar conclusão.
2. **Manifesto:** o CI atual verifica integridade e assinatura, mas usa conversão direta em dicionário sem rejeitar campos duplicados e não exige validade temporal, formato, projeto, canal, sequência monotônica e compatibilidade de base para o pacote stable. A simulação verifica parte desses itens, porém não valida a política de sequência nem base_sha256. Definir esquema e política compatíveis com o atualizador real; testar entradas inválidas e limites, distinguindo pacotes históricos de teste do canal stable.
3. **Cobertura de simulação:** o gatilho atual observa apenas alterações em ksd-publication-test.yml na develop. Alterações em payload, manifesto, assinatura, chave pública ou validador não disparam por si mesmas uma nova simulação. Propor ampliação dos gatilhos e garantir evidência de autorização para o SHA candidato, sem publicar.
4. **Raiz de confiança e revisão:** a referência do fingerprint está no próprio workflow candidato, que pode ser alterado junto com a chave. Conferir fingerprint por fonte independente, revisar mudanças de workflows e considerar proteção independente quando houver revisor confiável. O check obrigatório não é uma auditoria independente e a regra permite zero aprovações humanas.
5. **Validade:** o manifesto stable da referência vence em 11/01/2027 às 21h em Brasília. Não confundir versão do pacote remoto (1.3.0, sequência 12) com a versão efetivamente instalada; esta precisa ser verificada localmente. Renovação de manifesto requer assinatura local e aprovação explícita.
6. **Permissões administrativas:** os detalhes dos environments e permissões globais de Actions não puderam ser consultados por esta integração. O comportamento de rejeição/autorização observado confirma a barreira na execução testada, mas não verifica todas as configurações administrativas.
7. **Limites dos testes:** os testes funcionais extraem funções Lua isoladas; não executam o KOReader completo. Testes de falha criptográfica em computador não comprovam comportamento do atualizador no Kindle.

Nenhuma alteração de código, workflow, manifesto, chave ou regra de proteção foi feita nesta revisão. O PR #2 deve permanecer em rascunho enquanto as pendências relevantes à integração forem avaliadas. Qualquer alteração futura dos workflows deve ser desenvolvida e testada fora de main, sem alterar a versão estável.

## Evidências do reforço isolado — 13/12/2026

- Branch de trabalho: hardening/ksd-fase-4e; PR #2 preservado no SHA 609cdb0.
- Commit 49621f2: validador Python de manifestos, sete grupos de testes unitários (com subcasos), validação de sequência contra main e ampliação dos gatilhos. [CI aprovado, 6/6 jobs](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/49124823479).
- Commit 18f249a: adiciona verificação da assinatura da referência publicada e habilita a simulação explicitamente na branch isolada, mantendo o ambiente publication-test e a aprovação humana. Novas execuções: [CI](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/49125072498) e [simulação](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/49125072500). Não considerar aprovadas sem conferir suas conclusões.
- A progressão verifica apenas a referência publicada na main; não representa a sequência persistida em cada Kindle. A validação do base_sha256 verifica formato, não compatibilidade com o payload instalado. Renovação de manifesto alterado exige sequência superior nesta política proposta. Confirmar compatibilidade com o carregador antes de integração.
- O gatilho da branch isolada é específico para esta validação; revisar sua necessidade antes da integração definitiva. Não relaxar a proteção do ambiente para permitir uma simulação.
- Registros anteriores: OTA 4A, 7/7 testes físicos reportados; OTA 4C, backup e recuperação simulada; OTA 4D, instalação de V1.0 para V1.0.1 e restauração de V1.0 reportadas. Última versão instalada relatada anteriormente: V1.1.1. Não confundir com o pacote remoto V1.3.0. A revisão do carregador efetivamente instalado e a interrupção durante instalação continuam pendentes. Não foi localizada uma cópia verificável do ZIP OTA 4D nesta revisão.

### Resultado definitivo da simulação isolada

Em 13/12/2026, a tentativa 2 da execução 49125072500 foi concluída com sucesso (7/7 jobs), após inclusão específica da branch hardening/ksd-fase-4e na lista do ambiente publication-test e autorização manual. Commit validado: 18f249a12f2593f83d34b5d1cc0e3abfd2339950. O log confirma assinatura do candidato e da referência publicada, validação dos três manifestos, validade e progressão do stable perante a main no SHA bbcbd0f6f3018e2b3696df73b852eb54bcbaaaa3. Nenhuma publicação real ou assinatura com chave privada de produção ocorreu. [Log](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/49125072500/job/151120467797).

Remover a autorização temporária da branch isolada no ambiente publication-test após o teste, mantendo develop e a revisão manual. Remoção ainda não confirmada. PR #2 permanece em rascunho no SHA 609cdb0. A compatibilidade da base com o Kindle instalado e o rollback físico permanecem pendentes; a simulação não os comprova.

## Auditoria do código local do atualizador — 13/12/2026

Foram inspecionadas as cópias ZIP fornecidas pelo proprietário, sem executar o plugin ou publicar seu conteúdo. O main.lua do Smart Display tem 123566 bytes e SHA-256 d414a81f6dd5a5b46f44c64c4c41a6a1ff6095ff4facb8270354d9cad4a71eb2, correspondente ao pacote V1.3.0. O service.lua do atualizador declara KSD OTA 5 e possui SHA-256 4eab746cf8040714864674cca6f6fd0748340e77d3a6c3971c83e8628132a993. A chave pública DER incorporada corresponde ao fingerprint de referência dos workflows. O baseline.txt corresponde ao hash de recuperação incorporado no código.

Evidência estática: service.lua linhas 78–145 (estado, escrita temporária, sync e base), 147–177 (manifesto estrito, autenticação, base, tamanho e sintaxe), 178–205 (preparação, backup e instalação), 206–219 (recuperação mantendo a sequência), 227–270 (confirmações e interface). O plugin de diagnóstico é separado.

Diferenças do CI de hardening em relação ao dispositivo: a ordem dos campos do stable é fixa; o dispositivo limita sequência a 999999999, versão a 24 caracteres, manifesto baixado a 2048 bytes, pacote a 1 MiB, validade restante a 45 dias e exige relógio >= 1797033600. Exige base_sha256 igual ao hash ativo e sha256 diferente do ativo. O CI atual não impõe todas essas condições; harmonizar os limites e testar casos de fronteira. A comparação com main não comprova a base de cada Kindle. Renovação de manifesto para um payload já instalado não equivale a uma nova instalação.

Riscos residuais: gravações do estado e do backup são separadas; uma interrupção entre a substituição do backup e a atualização do estado pode deixar o backup anterior sem correspondência com seu hash registrado. O arquivo ativo ainda deve permanecer intacto nesse intervalo; recuperação pela base local é prevista. A durabilidade sob perda abrupta de energia depende também do sistema de arquivos; não foi comprovada. A ativação grava o marcador antes do estado; interrupção nesse ponto pode bloquear a ativação e requer procedimento de recuperação que não reduza a sequência. Não foi executado LuaJIT neste ambiente local nem um teste físico.

Os ZIPs recebidos não contêm o estado OTA efetivo (DataStorage:getSettingsDir()/ksd-ota-release-v1). Conferir pelo menu somente de leitura KSD OTA: verificar estado; confirmar sequência máxima, arquivo atual, pendência, backup e base. Não ativar de novo, restaurar ou instalar para obter essa informação. O código do dispositivo permanece inalterado. Confirmação da remoção da permissão temporária do ambiente publication-test permanece pendente.

### Diagnóstico no Kindle físico — 13/12/2026

A consulta de estado executada pelo proprietário no KOReader reportou: sequência máxima 12; arquivo atual OK; instalação sem pendência; backup anterior OK; base V1.1 OK. A cópia fornecida de main.lua tem 123566 bytes e SHA-256 igual ao manifesto remoto V1.3.0. O diagnóstico confirma consistência atual do estado e dos hashes locais conforme o service.lua, mas não exercita a restauração, nem simula falhas de energia ou verifica a durabilidade do armazenamento. Nenhuma restauração ou instalação adicional é necessária para esta consulta. Preservar a sequência 12 e manter o dispositivo em uso normal. Próxima etapa técnica: alinhar os limites e o esquema do validador de CI ao atualizador KSD OTA 5 e testar cenários de interrupção em ambiente isolado, sem alterar o Kindle. Remoção da permissão temporária de publication-test ainda não confirmada.

### Alinhamento KSD OTA 5 — 13/12/2026

Commit isolado e72db1a: validador stable respeita ordem dos campos, limites de download, formato numérico, relógio mínimo, validade de 45 dias e rejeição de bytecode. O modelo de elegibilidade verifica sequência superior, base ativa, ausência de pendência e payload diferente. Para novos payloads, a política proposta exige base igual ao payload publicado; isso não garante compatibilidade com aparelhos em outra versão. Renovação do mesmo payload exige sequência superior e preserva versão e base; não é nova instalação em aparelhos já atualizados. Testes históricos não recebem a regra de validade corrente do stable.

[Execução CI](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/49130337576): logs do job de integridade confirmam 15 testes Python aprovados (11 de manifesto e 4 de modelo de recuperação), assinatura da referência e três manifestos íntegros. O modelo de recuperação assume escritas duráveis e atômicas por arquivo e não executa o service.lua: evidencia a janela de divergência do backup e a ativação incompleta, não corrige essas janelas nem prova tolerância física à perda de energia. Não foi realizada instalação ou restauração no Kindle. O gatilho temporário da simulação foi removido do workflow isolado, mantendo apenas develop; não houve alteração administrativa da lista do ambiente, cuja remoção da branch temporária ainda deve ser confirmada. O novo SHA precisa de validação final do CI e simulação controlada antes de integração. PR #2 permanece separado e em rascunho.

### Validação local de funções reais do atualizador — 13/12/2026

CI do commit e72db1a concluído com sucesso (6/6 jobs; 15 testes Python adicionais). Fonte local reaberta: service.lua SHA-256 4eab746cf8040714864674cca6f6fd0748340e77d3a6c3971c83e8628132a993; CRC do ZIP íntegro. Executadas as funções parseManifest, ready, install e recover extraídas do service.lua em Lua 5.4 local, com adaptadores em memória para armazenamento, hash, autenticação e verificação do payload. Não executado o plugin completo nem a camada FFI do KOReader. O parser real aceitou o caso válido e rejeitou 10 casos inválidos: sequência igual/anterior, expiração, validade acima de 45 dias, tamanho acima de 1 MiB, base incorreta, payload igual, sequência fora do limite, versão longa e linha extra.

Injeção de falha imediatamente após cada uma das quatro escritas duráveis simuladas da função install: backup, reserva do estado, substituição do alvo e estado final. Os quatro cenários preservaram a sequência registrada, detectaram pendências quando aplicável e permitiram recuperar estado consistente. No intervalo entre backup e reserva, o backup deixou de corresponder ao estado anterior, exigindo a base local no cenário testado. A instalação sem interrupção também passou. As escritas da recuperação não foram interrompidas neste ensaio. O teste não representa falha durante uma escrita, corrupção do sistema de arquivos, criptografia no dispositivo ou execução em LuaJIT; não comprova segurança física contra perda de energia. A janela de ativação incompleta permanece sem correção. Não publicar os arquivos pessoais recebidos nem alterar o atualizador instalado sem revisão e autorização específicas.

Próximo marco: revisar a política de integração e validar a simulação do SHA final em develop após autorização explícita. Nenhum merge ou publicação foi realizado; a autorização temporária do ambiente publication-test permanece não confirmada como removida.

### Integração autorizada em develop — 13/12/2026

Após autorização do proprietário, a branch develop avançou por fast-forward de 609cdb0 para e72db1a, sem force push. A comparação confirmou 3 commits adicionais, 5 arquivos de infraestrutura/testes e nenhum pacote OTA alterado. PR #2 continua em rascunho, com 16 commits e 7 arquivos adicionados em relação à main, que permanece em bbcbd0f. Execuções de validação após integração: [CI push](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/49130773101), [CI pull request](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/49130777221), [simulação controlada](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/49130773172). A conclusão destas execuções e a autorização manual da simulação devem ser verificadas antes de qualquer integração à main. Não houve merge na main, publicação real, alteração do Kindle ou uso da chave privada. Remoção da autorização temporária no ambiente publication-test ainda não confirmada.

### Validação após integração em develop — 13/12/2026

Commit e72db1a: CI push 49130773101 e CI pull_request 49130777221 concluídos com sucesso (6/6 jobs cada). Simulação 49130773172 concluída com sucesso (7/7 jobs) após aprovação manual. O log do job 151133298860 confirma identidade da chave pública, assinatura do candidato e da referência main bbcbd0f, integridade, validade e progressão dos manifestos. Nenhuma atualização real publicada e nenhuma chave privada de produção utilizada. O PR #2 permanece em rascunho, sem merge, com 16 commits e 7 arquivos exclusivamente de infraestrutura/testes e chave pública; o payload e os manifestos existentes permanecem inalterados. A regra Validacao-Obrigatoria-KSD continua ativa. A autorização da simulação não autoriza o merge na main. Pendências: autorização específica para integração à main, confirmação da remoção da regra temporária do ambiente e riscos de perda de energia/ativação incompleta no atualizador já documentados. A documentação continua em branch separada.

### Integração definitiva à main — 13/12/2026

O proprietário autorizou explicitamente o merge do PR #2 de develop para main, preservando o pacote OTA V1.3.0 e sem publicar nova atualização. Foram reconfirmados o SHA e72db1a, os três rulesets ativos, os checks obrigatórios e as três execuções aprovadas 49130773101, 49130777221 e 49130773172. O PR foi retirado do rascunho e integrado pelo GitHub com merge commit 34e96bf3df7064215f7a9c6e8ded583d040bef12, sem force push nem alteração de regras. A verificação posterior confirmou PR fechado e merged, main no SHA de integração, somente sete arquivos adicionados (1039 linhas) e os 12 arquivos preexistentes com os mesmos identificadores Git antes e depois, inclusive ksd-main.lua, ksd-manifest.txt e ksd-manifest.sig. Não houve publicação de nova versão nem uso da chave privada. [PR integrado](https://github.com/cleitonguedes88-wq/kindle-smart-display/pull/2).

A integração da infraestrutura da Fase 4E está concluída. Permanecem como riscos residuais os cenários de perda de energia e ativação interrompida do atualizador físico, sem evidência de falha no diagnóstico corrente. A autorização temporária de hardening/ksd-fase-4e no ambiente publication-test ainda não foi confirmada como removida. O manifesto V1.3.0 continua com validade até 11/01/2027 às 21h de Brasília. A documentação permanece na branch separada; não integrada por este PR.

### Diagnóstico OTA V2 físico e portão da V1.4.0 — 13/12/2026

Fotografia fornecida pelo proprietário: seis testes básicos aprovados no Kindle, RSA/SHA-256 válida (1), arquivo alterado rejeitado (0), assinatura alterada rejeitada (0), HTTPS GitHub (curl 0), nome incorreto e certificado não confiável rejeitados (curl 60 ambos). O código local ksd_ota_diagnostico.koplugin/main.lua, linhas 58–85, confirma que “OTA ainda não habilitado” é texto fixo do teste bem-sucedido, não consulta o estado do serviço OTA. Nenhuma reativação é indicada; diagnóstico de estado anterior confirma sequência 12, arquivo e backups OK, sem pendência. O diagnóstico básico não testa instalação, rollback ou perda de energia.

Reconsulta remota: PR #2 integrado; main 34e96bf3df7064215f7a9c6e8ded583d040bef12 mantém manifesto stable V1.3.0 sequência 12. Fase 5E no commit bb1f6636f5b4e55285ecc7d24322bf8ad48f8517; [CI 49140965547](https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/49140965547) aprovado; logs job 151165535766 confirmam candidato V1.4.0 não assinado, 137242 bytes, SHA-256 6f95bb47ba2873f3b3d2cda3e0027b3933c1c5de991c2669aa8dfe98d5d6c625, sequência 13 em rascunho, cinco rejeições de elegibilidade/integridade e 15 testes de manifesto/modelo. Expiração deve ser regenerada antes de assinatura. Fase 5B (serviço OTA) permanece separada, sem implantação. Não assinar/publicar sem autorização específica; conferir carga e conexão no momento da instalação. Não há confirmação administrativa de remoção da permissão temporária. Nenhum arquivo de produção alterado nesta consulta.

### Publicação autorizada V1.4.0 — 13/12/2026

O proprietário autorizou expressamente a publicação oficial da V1.4.0, sequência OTA 13. Antes do merge foram reconfirmados o head 0c2215a171061044f69b5e323f49fa9b9d0e39c2, a base main 34e96bf3df7064215f7a9c6e8ded583d040bef12, os seis jobs aprovados do CI 49143451697 e o check obrigatório Validacao final KSD da integração 15368, as três regras ativas e os três blobs assinados/validados. O PR #4 foi retirado do rascunho e integrado por merge 85ef7d92cb531ea60233316822a9b13d802c73b2. A leitura posterior da main confirma versão 1.4.0, sequência 13, payload de 137242 bytes SHA-256 6f95bb47ba2873f3b3d2cda3e0027b3933c1c5de991c2669aa8dfe98d5d6c625, base V1.3.0, expiração 1799712000 (11/01/2027 21h Brasília), assinatura blob 50647544946b32407b2a232b9f1560afcfaba694 e chave pública inalterada. Apenas os três arquivos OTA foram modificados; nenhuma alteração de regras. A instalação física ainda não foi executada, nem foi comprovada propagação por cache CDN no dispositivo. Fase 5B segue separada. Orientar consulta OTA manual e verificar versão/sequência antes de confirmar instalação; manter bateria carregada, reiniciar KOReader após sucesso e verificar estado. Permanecem riscos físicos de interrupção de energia e ausência de confirmação administrativa sobre a regra temporária do ambiente. [PR #4](https://github.com/cleitonguedes88-wq/kindle-smart-display/pull/4).

### Instalação física V1.4.0 e diagnóstico pós-reinício — 13/12/2026

As fotografias fornecidas pelo proprietário confirmam: recebimento via Wi-Fi e autenticação da V1.4.0 sequência 13; mensagem de instalação no disco e backup preservado; após reinício do KOReader, painel do Smart Display com identificação V1.4.0, Wi-Fi ativo, bateria 83%, brilho 5%, retorno automático e inicialização automática ativos, intervalo de retorno 1 minuto e atualização do clima 15 minutos; diagnóstico OTA posterior com sequência máxima 13, arquivo atual OK, instalação sem pendência, backup anterior OK e base V1.1 OK. Implantação OTA e verificação de consistência pós-reinício aprovadas no dispositivo. Não foi exercitada restauração nem simulada perda abrupta de energia. Pendentes: testes funcionais das quatro telas, controladoras Magic Home e cenas, persistência das preferências após alteração, medição de autonomia, e confirmação administrativa da retirada da autorização temporária de publication-test. Não alterar o atualizador nem o canal estável nesta verificação.

### Aceite funcional da V1.4.0 pelo proprietário — 13/12/2026

O proprietário confirmou aprovação de 8/8 testes no Kindle: relógio (hora/data), iluminação (ligar/desligar fitas), cenas cadastradas, previsão diária por horário, previsão semanal de sete dias, navegação entre as quatro telas, abertura/fechamento do painel oculto e preservação das preferências. Esses resultados complementam as fotografias da instalação OTA, execução V1.4.0 e diagnóstico pós-reinício (sequência 13, arquivo atual OK, sem pendência, backup anterior OK, base V1.1 OK). Implantação e aceite funcional da V1.4.0 concluídos. Resultados funcionais reportados pelo proprietário, sem instrumentação independente. Autonomia real não medida; resistência a perda abrupta de energia e restauração física nesta versão não exercitadas. Fase 5B permanece separada e não implantada; qualquer candidato futuro deverá considerar base instalada V1.4.0 e sequência máxima 13. Confirmar remoção da autorização temporária de publication-test. Não modificar main, pacote assinado ou Kindle nesta etapa. Manifesto válido até 11/01/2027 21h Brasília.
