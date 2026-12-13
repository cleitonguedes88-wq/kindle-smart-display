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
