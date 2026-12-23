# 7.2. Vistas, Papéis e Controlo de Acesso

## 1. Visão Geral

A implementação das vistas (`VIEW`), papéis (`ROLE`), utilizadores (`USER`) e privilégios (`GRANT`/`REVOKE`) encontra-se no script `sql/views_roles.sql`, e os respetivos testes de validação em `sql/test_access_control.sql`.

Toda a solução foi desenhada a partir dos **atores e necessidades de acesso definidos na Fase 1 (secção 5.4)** e das **decisões de normalização da Fase 2 (secção 6.2)**, aplicando o **princípio do menor privilégio**.

---

## 2. Vistas (`VIEW`) Definidas e Justificação

| Vista | Natureza | Objetivo e Justificação no Domínio | Rastreabilidade |
|---|---|---|---|
| `vw_resumo_financeiro_reserva` | Leitura (junções e agregação) | Calcula dinamicamente o valor de alojamento (`num_noites × preco_noite`), total de serviços (`quantidade × preco_aplicado`), valor total da reserva, montante pago e montante pendente. Evita armazenar valores derivados na tabela `reserva` (mantendo 3NF/BCNF) e oculta dados pessoais sensíveis do cliente (`nif`, `doc_identificacao`, `email`, `telemovel`). | 6.2 (secção 6.4), RD06 |
| `vw_reservas_porto` | Leitura (vista definida sobre outra vista) | Define-se a partir de `vw_resumo_financeiro_reserva`, filtrando exclusivamente as reservas do Hotel UFP Porto (`id_hotel = 1`). Permite disponibilizar aos papéis locais apenas a informação do seu hotel. | 5.4 (Rececionista / Gestor de Hotel) |
| `vw_faturacao_mensal_hotel` | Leitura (agregada) | Apresenta a receita mensal efetivamente paga por unidade hoteleira (`ano`, `mes`, `total_reservas_pagas`, `total_transacoes`, `receita_total`), deduplicando reservas multi-quarto e sem expor dados pessoais de clientes. | Q07, 5.4 (Gestor de Cadeia) |
| `vw_quartos_porto` | Simples atualizável | Expõe apenas os quartos do Hotel UFP Porto (`id_hotel = 1`). Cumpre as condições de vista simples atualizável (apenas uma relação na cláusula `FROM`, apenas nomes de atributos no `SELECT`, sem `DISTINCT`, `GROUP BY` ou `HAVING`, e incluindo os atributos `NOT NULL`), permitindo atualizar o estado de manutenção ou gerir quartos do Porto sem conceder acesso à tabela `quarto`. | 5.4 (Rececionista / Gestor de Hotel), RD02 |
| `vw_funcionarios_porto` | Simples atualizável | Expõe apenas os colaboradores afetos ao Hotel UFP Porto (`id_hotel = 1` e `cargo <> 'gestor_cadeia'`). Por incluir todos os atributos `NOT NULL`, permite ao Gestor de Hotel consultar e gerir a equipa da sua unidade sem aceder a dados de funcionários de outros hotéis nem do Gestor de Cadeia. | 5.4 (Gestor de Hotel), RN08 |

---

## 3. Rastreabilidade: Ator → Necessidade de Acesso → ROLE → Privilégios

Foi utilizada uma **cadeia de papéis** (*chain of roles*) que reflete a hierarquia organizacional da cadeia hoteleira, evitando duplicação de privilégios:

```text
role_rececionista_porto  →  role_gestor_hotel_porto  →  role_gestor_cadeia
         ↓                           ↓                           ↓
   user_rec_porto            user_gestor_porto          user_gestor_cadeia
```

| Ator (Fase 1) | Necessidade de Acesso | `ROLE` (e Utilizador) | Privilégios Atribuídos |
|---|---|---|---|
| **Rececionista** | Consultar e gerir a disponibilidade/estado dos quartos do seu hotel, efetuar check-in/check-out, registar/alterar reservas, registar serviços adicionais e emitir/consultar pagamentos — restrito ao hotel a que está afeto. | `role_rececionista_porto` (`user_rec_porto`) | • `SELECT` em `hotel`, `tipo_quarto`, `servico`, `hotel_servico` (catálogo apenas de leitura);<br>• `SELECT, UPDATE` em `vw_quartos_porto` e `SELECT` em `vw_reservas_porto`;<br>• `SELECT, INSERT, UPDATE` em `cliente`, `reserva`, `pagamento` (sem `DELETE`, protegendo o histórico);<br>• `SELECT, INSERT, UPDATE, DELETE` em `reserva_quarto`, `reserva_servico`.<br>• **Sem acesso** direto às tabelas `quarto` e `funcionario`, nem a `vw_funcionarios_porto` ou `vw_faturacao_mensal_hotel`. |
| **Gestor de Hotel** | Acesso completo aos dados do seu hotel (quartos, funcionários, reservas, faturação e serviços) — restrito ao hotel a que está afeto. | `role_gestor_hotel_porto` (`user_gestor_porto`) | • **Herda** todos os privilégios de `role_rececionista_porto`;<br>• `INSERT, DELETE` em `vw_quartos_porto`;<br>• `SELECT, INSERT, UPDATE, DELETE` em `vw_funcionarios_porto`;<br>• `INSERT, UPDATE, DELETE` em `hotel_servico`;<br>• `DELETE` em `reserva`.<br>• **Sem acesso** direto às tabelas `quarto` e `funcionario`, sem acesso a `vw_faturacao_mensal_hotel`, sem alteração de tarifas globais (`tipo_quarto`, `servico`) nem eliminação de hotéis (`hotel`). |
| **Gestor de Cadeia** | Acesso completo a todos os hotéis da cadeia — consulta e análise agregada de ocupação, faturação e desempenho entre hotéis, e gestão de dados de qualquer hotel. | `role_gestor_cadeia` (`user_gestor_cadeia`) | • **Herda** todos os privilégios de `role_gestor_hotel_porto`;<br>• `SELECT, INSERT, UPDATE, DELETE` em todas as tabelas base (`hotel`, `tipo_quarto`, `quarto`, `servico`, `funcionario`, `cliente`, `pagamento`);<br>• `SELECT` em `vw_resumo_financeiro_reserva` e `vw_faturacao_mensal_hotel`.<br>• **Sem privilégios de alteração de esquema** (`DROP`/`ALTER TABLE`), por não ser proprietário das tabelas nem superutilizador. |

> **Nota sobre a restrição por hotel:** O controlo de acesso por unidade hoteleira é demonstrado de forma concreta para o **Hotel UFP Porto (`id_hotel = 1`)** através das vistas `vw_quartos_porto`, `vw_reservas_porto` e `vw_funcionarios_porto`. O mesmo modelo replica-se diretamente para as restantes unidades da cadeia (Lisboa e Algarve) criando vistas e papéis análogos por unidade.

---

## 4. Aplicação do Princípio do Menor Privilégio

1. **Revogação sobre `PUBLIC` (`REVOKE`):** É executado `REVOKE ALL ON ALL TABLES IN SCHEMA public FROM PUBLIC`, garantindo que nenhum utilizador acede a tabelas ou vistas sem autorização explícita.
2. **Autorização sobre vistas sem privilégios nas tabelas base:** Conceder `SELECT` ou `UPDATE` sobre uma vista não concede privilégios sobre as tabelas subjacentes. Assim, `user_rec_porto` e `user_gestor_porto` operam sobre `vw_quartos_porto` e `vw_funcionarios_porto` sem terem permissão para consultar diretamente `quarto` ou `funcionario`.
3. **Separação de responsabilidades e proteção do esquema:**
   * O rececionista não acede a dados de recursos humanos (`funcionario`) nem pode apagar clientes, reservas ou pagamentos;
   * O gestor de hotel não pode alterar tarifas globais da cadeia (`tipo_quarto`) nem consultar a faturação de outras unidades (`vw_faturacao_mensal_hotel`);
   * O gestor de cadeia possui acesso total aos dados, mas não dispõe de autorizações de modificação do esquema (`DROP TABLE`, `ALTER TABLE`).

---

## 5. Testes de Controlo de Acesso (`sql/test_access_control.sql`)

Rastreabilidade: **necessidade de acesso → privilégio → teste**

| ID | Utilizador (`ROLE`) | Operação Testada | Resultado Esperado | Resultado Observado |
|---|---|---|---|---|
| **T1** | `user_rec_porto` (`role_rececionista_porto`) | `SELECT` em `vw_reservas_porto` | Permitido | Permitido (devolveu `id_reserva`, `nome_cliente`, `estado_reserva`, `valor_total_reserva`, `total_pago`) |
| **T2** | `user_rec_porto` (`role_rececionista_porto`) | `UPDATE` de `estado_manutencao` em `vw_quartos_porto` | Permitido | Permitido (`UPDATE 1` na alteração e `UPDATE 1` na reposição) |
| **T3** | `user_rec_porto` (`role_rececionista_porto`) | `SELECT` direto na tabela `quarto` | Recusado (`permission denied for table quarto`) | Recusado (`ERROR: permission denied for table quarto`) |
| **T4** | `user_rec_porto` (`role_rececionista_porto`) | `SELECT` em `funcionario` e `vw_funcionarios_porto` | Recusado (`permission denied`) | Recusado (`ERROR: permission denied for table funcionario` e `ERROR: permission denied for view vw_funcionarios_porto`) |
| **T5** | `user_rec_porto` (`role_rececionista_porto`) | `DELETE` em `cliente` | Recusado (`permission denied for table cliente`) | Recusado (`ERROR: permission denied for table cliente`) |
| **T6** | `user_rec_porto` (`role_rececionista_porto`) | `UPDATE` em `tipo_quarto` | Recusado (`permission denied for table tipo_quarto`) | Recusado (`ERROR: permission denied for table tipo_quarto`) |
| **T7** | `user_gestor_porto` (`role_gestor_hotel_porto`) | `SELECT` em `vw_reservas_porto` (herdado) | Permitido | Permitido (devolveu `id_reserva`, `nome_cliente`, `valor_total_reserva`) |
| **T8** | `user_gestor_porto` (`role_gestor_hotel_porto`) | `SELECT` em `vw_funcionarios_porto` | Permitido | Permitido (devolveu `id_funcionario`, `nome`, `cargo`) |
| **T9** | `user_gestor_porto` (`role_gestor_hotel_porto`) | `SELECT` direto na tabela `funcionario` | Recusado (`permission denied for table funcionario`) | Recusado (`ERROR: permission denied for table funcionario`) |
| **T10** | `user_gestor_porto` (`role_gestor_hotel_porto`) | `SELECT` em `vw_faturacao_mensal_hotel` | Recusado (`permission denied for view vw_faturacao_mensal_hotel`) | Recusado (`ERROR: permission denied for view vw_faturacao_mensal_hotel`) |
| **T11** | `user_gestor_porto` (`role_gestor_hotel_porto`) | `UPDATE` em `tipo_quarto` e `DELETE` em `hotel` | Recusado (`permission denied`) | Recusado (`ERROR: permission denied for table tipo_quarto` e `ERROR: permission denied for table hotel`) |
| **T12** | `user_gestor_cadeia` (`role_gestor_cadeia`) | `SELECT` em `vw_faturacao_mensal_hotel` | Permitido | Permitido (devolveu `id_hotel`, `nome_hotel`, `ano`, `mes`, `total_reservas_pagas`, `total_transacoes`, `receita_total`) |
| **T13** | `user_gestor_cadeia` (`role_gestor_cadeia`) | `SELECT` na tabela `funcionario` | Permitido | Permitido (devolveu `id_funcionario`, `id_hotel`, `nome`, `cargo`) |
| **T14** | `user_gestor_cadeia` (`role_gestor_cadeia`) | `UPDATE` em `tipo_quarto` (dentro de `BEGIN ... ROLLBACK`) | Permitido | Permitido (`BEGIN`, `UPDATE 1`, `ROLLBACK`) |
| **T15** | `user_gestor_cadeia` (`role_gestor_cadeia`) | `DROP TABLE hotel_servico` | Recusado (`must be owner of table hotel_servico`) | Recusado (`BEGIN`, `ERROR: must be owner of table hotel_servico`, `ROLLBACK`) |

---

## 6. Como Executar e Reproduzir

```bash
chcp 65001
psql -U postgres -d postgres -v ON_ERROR_STOP=1 -f sql/schema.sql
psql -U postgres -d hotel_db -v ON_ERROR_STOP=1 -f sql/seed.sql
psql -U postgres -d hotel_db -v ON_ERROR_STOP=1 -f sql/views_roles.sql
psql -U postgres -d hotel_db -f sql/test_access_control.sql
```

*(Nota: o script de testes deve ser executado **sem** `-v ON_ERROR_STOP=1` para permitir observar no terminal os erros esperados de permissão nos testes negativos.)*