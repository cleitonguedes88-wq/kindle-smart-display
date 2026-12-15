# KSD V1.7.0 — protocolo de validação física protegida

## Identidade imutável
- Estável publicada: V1.6.0, sequência 20, commit 1ce4ae0893180eb7556008354dfaa3a5ca03fb0d.
- SHA-256 estável: 23ba73b02c38d3ebd54fe704525097672fad98817da1a1f75b875a77ebe319a3.
- Candidato: 457d0c4c630dc79e1e21295aa217cf01f80583c9.
- Blob candidato: 86d199ae5a5ec3398822c16882770b9acdd000bf.
- SHA-256 candidato: 0d0b47beb348cf9f0b27ec34a76d96d1e388e0e1f655b32f10ed915c695b1c97.
- Tamanho candidato: 163299 bytes.
- Testes integrados aprovados: https://github.com/cleitonguedes88-wq/kindle-smart-display/actions/runs/49674054662.
- A comparação com a main contém somente ksd-main.lua.

## Pré-validação oficial (sem assinatura, sem publicação)
Na página Actions, workflow KSD - Publicacao remota protegida, selecionar main e Run workflow:
candidate_commit: 457d0c4c630dc79e1e21295aa217cf01f80583c9
payload_sha256: 0d0b47beb348cf9f0b27ec34a76d96d1e388e0e1f655b32f10ed915c695b1c97
version: 1.7.0
preview_only: true (obrigatório nesta etapa).
O preview valida baseline assinada, ancestralidade, arquivo único, digest, sequência, manifesto e compilação. Não instala nem assina. Não criar issue de publicação nesta etapa, porque esse evento pode iniciar o job de assinatura.

## Bloqueio de instalação experimental
O canal stable não oferece instalação pré-publicação de candidata conhecida. A fonte integral da revisão instalada do serviço OTA precisa ser recuperada e auditada antes de implementar qualquer mecanismo experimental. Não trocar main.lua diretamente, alterar state.txt, zerar contador, desabilitar assinatura ou apontar URLs a branches arbitrárias. Não introduzir SSH, acesso externo, chave privada no Kindle ou novo serviço pago.

## Requisitos propostos de um modo de teste
- Entrada manual explícita e restrita a candidato identificado por commit e SHA-256.
- Assinatura RSA-3072 com chave confiável, validação de manifesto, HTTPS, limites, expiração e integridade.
- Isolamento do estado estável, sem consumir ou reduzir sua sequência e sem alterar backups de produção.
- Recuperação testada para a V1.6.0 e preservação das configurações.
- Não abrir acesso de rede adicional nem instalar automaticamente.
- Revisar implementação real antes de decidir arquitetura; nenhum modo experimental foi implementado ainda.

## Aceitação física
Com Kindle conectado ao carregador, verificar relógio/degradê, Century Gothic, dia/noite, navegação e E-Ink, três fitas individuais/coletivas, intensidade, cenas, interrupções e perda Wi-Fi, clima diário/semanal, alertas, retorno e inicialização automáticos, preservação de preferências e estabilidade ao longo de 24h. Não interromper a energia durante uma gravação para simular falhas.
Registrar resultados reais, divergências e versão. Não declarar aprovação física com base em simulação.
Publicação estável posterior exige autorização expressa, assinatura, PR protegido e validação final. 
