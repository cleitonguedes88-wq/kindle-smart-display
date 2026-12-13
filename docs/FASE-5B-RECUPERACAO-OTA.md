# Fase 5B — Estabilidade e recuperação OTA

Início: 13/12/2026. Base main 34e96bf3df7064215f7a9c6e8ded583d040bef12. V1.3.0, sequência 12 preservada. Fase 5A: validação técnica aprovada; teste de autonomia adiado pelo proprietário, sem ganho físico comprovado.

## Objetivos
- Revisar a recuperação de uma instalação interrompida, preservando a sequência máxima e as assinaturas.
- Investigar a divergência entre backup e estado quando a energia é interrompida entre escritas, e a ativação incompleta entre marcador e estado.
- Desenvolver testes de interrupção e de recuperação repetida em ambiente isolado, incluindo falhas durante a própria recuperação e estado corrompido. Não presumir durabilidade do sistema de arquivos.
- Preservar o pacote estável, as chaves e as preferências existentes. Não instalar ou publicar automaticamente.

## Evidências e limites
A documentação da fase 4E registra os riscos acima. O modelo em tests/test_ota_recovery_model.py foi revisado: assume escritas atômicas e duráveis e não executa o atualizador real; a verificação de ativação apenas representa a condição de bloqueio. Nesta sessão a busca pelo ZIP original do atualizador não retornou o arquivo exato. É necessário recuperar e conferir o service.lua instalado antes de propor um patch real; a documentação não substitui o código. Por enquanto, limitar alterações a documentação e modelos experimentais.

Critérios para avançar: preservar autenticação e antirrepetição, identificar estados ambíguos sem reinicializar sequência, testar interrupções em cada ponto de persistência, estabelecer procedimento de retorno seguro e submeter instalação/publicação a autorização específica. Não interromper deliberadamente a energia do Kindle durante atualização.

## Código original recuperado e teste de interrupções — 13/12/2026

ZIP original localizado no ambiente de trabalho: ksd_ota_validacao.koplugin.zip. SHA-256 de service.lua confirmado: 4eab746cf8040714864674cca6f6fd0748340e77d3a6c3971c83e8628132a993. Revisão direta: activate (139–146), ready (160–165), install (188–205), recover (206–219), put (96–105) e loadState/saveState (128–135).

Execução local via texlua, com extração literal das quatro funções activate, ready, install, recover, adaptadores em memória para leitura, hash, autenticação, gravação e estado; injeção de erro imediatamente após cada gravação simulada concluída. 12 cenários: 2 ativação, 4 instalação, 3 restauração backup, 3 restauração base. Todas as asserções passaram. Ativação interrompida após marcador bloqueia nova ativação e ready; após estado inicial completo, ready funciona. Instalação interrompida após primeira escrita de backup deixa alvo válido e backup divergente. Após reserva de sequência 13, sequência permanece 13. Interrupções após reserva de recuperação ou substituição do alvo deixam pending; após estado final, ready funciona. Nos dez cenários de instalação/recuperação, repetir recuperação da base sem nova falha restaurou consistência e preservou maior sequência registrada. Isso confirma as lacunas, não certifica segurança física: o ensaio não executou put/read/loadState reais, FFI criptográfica, KOReader ou falha durante gravação; texlua não representa o runtime do Kindle.

Direção proposta: backup por conteúdo em dois slots ou nome baseado em hash, gravar novo backup antes de referenciá-lo no estado, preservar backup referenciado até confirmação; recuperação idempotente preservando highest; ativação incompleta deve falhar de forma segura e não permitir reinicialização automática de sequência. Não aplicar solução para ativação sem distinguir ativação inicial de perda de estado após uso. Modelo e testes antes de patch, sem migrar ou alterar dados existentes. Código original não enviado ao GitHub, nenhuma instalação, assinatura ou publicação.

## Modelo experimental de dois slots

Modelo Python isolado em experiments/5b; não é patch do service.lua. Cada etapa supõe escrita atômica durável. Antes da reserva, grava exclusivamente slot inativo; depois o estado referencia o novo slot e reserva sequência, então substitui alvo e finaliza. Recuperação preserva highest, inclusive ao restaurar base com backup corrompido. Ativação proposta grava estado antes do marcador e só completa marcador se o estado existente for consistente, sem reinicializar sequência; marcador sem estado, slot isolado e ausência total sem prova externa de primeira ativação bloqueiam. A prova externa é uma precondição abstrata ainda não implementada; perda total de estado não pode ser distinguida de primeira instalação por ausência de arquivos. Não há solução de migração, proteção contra restauração maliciosa de estado ou durabilidade física implementada. Dez testes novos, incluindo 40 combinações de pontos de interrupção de instalação e recuperação; CI isolado sem credenciais ou publicação. Nenhum arquivo pessoal do ZIP incluído.

## Revisão de ativação e estados inválidos

Execução 49133805950 aprovada: 4 testes antigos + 10 novos; pacote estável idêntico. Revisão identificou que estado estruturalmente consistente sem marcador não prova que seja recente (pode ser uma cópia antiga). Novo modelo exige limite mínimo de sequência externamente autenticado para completar marcador, sem alterar estado. Primeira ativação exige prova externa explícita e limite zero; ausência de arquivos não é prova. Formatos inválidos de slots, marcador, sequência, pendência e identidade falham fechados; rejeita verificação não booleana e identidade inválida. Seis testes adicionais. Limite externo continua hipótese abstrata, não mecanismo implementado: não há âncora monotônica física no modelo, e a restauração simultânea de estado e marcador antigos ainda não é detectável sem fonte confiável independente. Migração do OTA 5, formato real e patch Lua continuam pendentes. Nenhum dado ou arquivo do dispositivo enviado ou alterado.
