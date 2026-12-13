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
