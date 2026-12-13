# Fase 5C — Magic Home (experimental)

Base main 34e96bf3df7064215f7a9c6e8ded583d040bef12; V1.3.0, SHA-256 d414a81f6dd5a5b46f44c64c4c41a6a1ff6095ff4facb8270354d9cad4a71eb2. Independente das fases 5A/5B. A transição remota do atualizador (5B) aguarda preparação autorizada de release e validação física. Não misturar candidatos nem publicar. Custo adicional R$ 0,00; sem serviços pagos, credenciais ou conexão aos dispositivos nesta etapa.

## Auditoria e primeira correção
A consulta de estado por IP não verificava o MAC cadastrado, embora os comandos de energia/intensidade e cenas já verificassem modelo e identidade por ARP. Uma alteração DHCP pode exibir estado de outra controladora modelo 0x33. Patch experimental em experiments/5c/identity-refresh.patch: verifica MAC e rede após consulta, deixa estado/nível desconhecidos quando identidade não confirmada, sinaliza ausência de MAC, reduz limite de consulta de 5 para 2,5 segundos (sem promessa de latência real), não consulta entradas sem MAC; cadastro manual exige correspondência de MAC após consulta, antes de salvar. Nenhum comando de acionamento, protocolo, persistência ou layout alterado. ARP não é autenticação criptográfica; limitações de rede /24 existentes permanecem. A consulta manual de IP continua disponível. Não tenta reassociar automaticamente.

Ensaio local via texlua: loadfile do candidato completo aprovado; 10 cenários com funções literais extraídas e adaptadores de consulta/ARP/UI simulados: MAC correto, trocado, ausente na ARP, ausente no cadastro, timeout, modelo diferente, Wi-Fi indisponível, perda de Wi-Fi durante consulta, rota divergente, callback cancelado. Todos passaram. Cadastro manual revisado estaticamente, não exercitado no teste de UI. Candidato local SHA-256 52abe9188d785fb2a8038f9b6407c3aaa05f19e029eb2892d3f5ef469d3df3fd. Não executado LuaJIT ARM, KOReader nem rede real. Sem instalação, assinatura, publicação ou alteração da main.

## Próximos passos
- Validar patch reproduzível sobre main sem alterar pacote estável.
- Avaliar recuperação de IP por MAC com descoberta somente leitura, confirmação antes de salvar, sem reassociação silenciosa.
- Testar cancelamento/tempo limite e falhas parciais de cenas, sem reenvio de comandos.
- Integrar somente após revisão dos candidatos e aprovação da próxima versão; teste físico posterior.
