# 7.4. Testes de Integridade e Controlo de Acesso

## 1. Estratégia de Validação e Reprodutibilidade

Para validar os mecanismos de integridade implementados (Fase 2 e secção 7.3) e o controlo de acesso (secção 7.2), foram criados dois scripts SQL reprodutíveis:

- **`sql/7.4.test_integrity.sql`**: executa testes positivos e negativos sobre as restrições declarativas (`PRIMARY KEY`, `UNIQUE`, `FOREIGN KEY`, `ON DELETE RESTRICT`, `NOT NULL`, `CHECK`) e sobre os triggers (`trg_validarReserva` e `trg_gerirPagamento`). Cada teste corre dentro de `BEGIN; ... ROLLBACK;`, preservando o estado base de `seed.sql` e evitando que o erro de um teste negativo aborte os seguintes.
- **`sql/7.2.test_access_control.sql`**: executa testes positivos e negativos para cada papel (`role_rececionista_porto`, `role_gestor_hotel_porto` e `role_gestor_cadeia`) através dos respetivos utilizadores (`user_rec_porto`, `user_gestor_porto`, `user_gestor_cadeia`).

### Como reproduzir

```powershell
chcp 65001
$env:PGCLIENTENCODING = "UTF8"

psql -U postgres -d postgres -v ON_ERROR_STOP=1 -f sql/6.3.schema.sql
psql -U postgres -d hotel_db -v ON_ERROR_STOP=1 -f sql/6.4.seed.sql
psql -U postgres -d hotel_db -v ON_ERROR_STOP=1 -f sql/7.3.triggers.sql
psql -U postgres -d hotel_db -f sql/7.2.view_roles.sql
psql -U postgres -d hotel_db -P pager=off -f sql/7.4.test_integrity.sql
psql -U postgres -d hotel_db -P pager=off -f sql/7.2.test_access_control.sql
```

> **Nota:** Os scripts de teste (`7.4.test_integrity.sql` e `7.2.test_access_control.sql`) são executados intencionalmente **sem** `-v ON_ERROR_STOP=1`, pois os testes negativos produzem erros SQL esperados e validados.

---

## 2. Testes de Integridade Declarativa

Rastreabilidade: **regra de negócio / requisito → mecanismo de integridade → teste**

| ID | Tipo | Regra / Requisito | Mecanismo de Integridade | Cenário Testado | Resultado Esperado | Resultado Observado |
|---|---|---|---|---|---|---|
| **TI01** | Positivo | RD04, RD05, RN01, RN02, RN05 | `PK`, `FK`, `NOT NULL`, `UNIQUE`, `CHECK` | Inserção de cliente válido seguida de reserva válida (`2029-06-10` a `2029-06-12`). | Aceite (`INSERT 0 1` em `cliente` e `reserva`). | Aceite (`INSERT 0 1`, `INSERT 0 1`, `ROLLBACK`). |
| **TI02** | Positivo | **RN08** (Cargo vs. Hotel) | `CHECK` (`chk_cargo_hotel`) | Inserção de funcionário `gestor_cadeia` com `id_hotel = NULL`. | Aceite (`INSERT 0 1`). | Aceite (`INSERT 0 1`, `ROLLBACK`). |
| **TI03** | Negativo | Integridade de entidade (`PK`) | `PRIMARY KEY` (`reserva_quarto_pkey`) | Inserção de par `(id_reserva, id_quarto)` já existente em `reserva_quarto`. | Recusado (`unique constraint`). | Recusado: `duplicate key value violates unique constraint "reserva_quarto_pkey"` — `Key (id_reserva, id_quarto)=(1, 1) already exists.` |
| **TI04** | Negativo | **RN05** (NIF único) | `UNIQUE (nif)` (`cliente_nif_key`) | Inserção de cliente com `nif` já existente. | Recusado (`unique constraint`). | Recusado: `duplicate key value violates unique constraint "cliente_nif_key"` — `Key (nif)=(200000001) already exists.` |
| **TI05** | Negativo | **RN05** (Doc. de identificação único) | `UNIQUE (doc_identificacao)` (`cliente_doc_identificacao_key`) | Inserção de cliente com `doc_identificacao` já existente. | Recusado (`unique constraint`). | Recusado: `duplicate key value violates unique constraint "cliente_doc_identificacao_key"` — `Key (doc_identificacao)=(DOC00000001) already exists.` |
| **TI06** | Negativo | **D1 / RD02** (Quarto único por hotel) | `UNIQUE (id_hotel, num_quarto)` (`uq_quarto_hotel_num`) | Inserção de quarto `'101'` no `id_hotel = 1` (já existente). | Recusado (`unique constraint`). | Recusado: `duplicate key value violates unique constraint "uq_quarto_hotel_num"` — `Key (id_hotel, num_quarto)=(1, 101) already exists.` |
| **TI07** | Negativo | **RN01** (Cliente registado) | `FOREIGN KEY` (`reserva_id_cliente_fkey`) | Inserção de reserva com `id_cliente = 999999` (inexistente). | Recusado (`foreign key constraint`). | Recusado: `insert or update on table "reserva" violates foreign key constraint "reserva_id_cliente_fkey"` — `Key (id_cliente)=(999999) is not present in table "cliente".` |
| **TI08** | Negativo | **6.1** (Histórico de reservas) | `ON DELETE RESTRICT` (`reserva_id_cliente_fkey`) | Tentativa de eliminar cliente com reservas associadas. | Recusado (`RESTRICT`). | Recusado: `update or delete on table "cliente" violates RESTRICT setting of foreign key constraint "reserva_id_cliente_fkey" on table "reserva"` — `Key (id_cliente)=(4655) is referenced from table "reserva".` |
| **TI09** | Negativo | **RN01** (Cliente obrigatório) | `NOT NULL` em `reserva.id_cliente` | Inserção de reserva com `id_cliente = NULL`. | Recusado (`not-null constraint`). | Recusado: `null value in column "id_cliente" of relation "reserva" violates not-null constraint.` |
| **TI10** | Negativo | **RD04 / RN05** (NIF obrigatório) | `NOT NULL` em `cliente.nif` | Inserção de cliente com `nif = NULL`. | Recusado (`not-null constraint`). | Recusado: `null value in column "nif" of relation "cliente" violates not-null constraint.` |
| **TI11** | Negativo | **RN02** (Check-out > Check-in) | `CHECK` (`chk_datas_reserva`) | Inserção de reserva com `data_checkin = data_checkout = '2029-07-05'`. | Recusado (`check constraint`). | Recusado: `new row for relation "reserva" violates check constraint "chk_datas_reserva".` |
| **TI12** | Negativo | **RN06** (Valores monetários positivos) | `CHECK` (`chk_pagamento_valor`) | Inserção de pagamento com `valor_prestacao = -50.00`. | Recusado (`check constraint`). | Recusado: `new row for relation "pagamento" violates check constraint "chk_pagamento_valor".` |
| **TI13** | Negativo | **RN07** (Domínio de método de pagamento) | `CHECK` (`chk_pagamento_metodo`) | Inserção de pagamento com `metodo_pagamento = 'criptomoeda'`. | Recusado (`check constraint`). | Recusado: `new row for relation "pagamento" violates check constraint "chk_pagamento_metodo".` |
| **TI14** | Negativo | **RN08** (`gestor_cadeia` sem hotel) | `CHECK` (`chk_cargo_hotel`) | Inserção de `gestor_cadeia` com `id_hotel = 1`. | Recusado (`check constraint`). | Recusado: `new row for relation "funcionario" violates check constraint "chk_cargo_hotel".` |
| **TI15** | Negativo | **RN08** (`rececionista` com hotel) | `CHECK` (`chk_cargo_hotel`) | Inserção de `rececionista` com `id_hotel = NULL`. | Recusado (`check constraint`). | Recusado: `new row for relation "funcionario" violates check constraint "chk_cargo_hotel".` |
| **TI16** | Negativo | **RD06 / 6.1** (Consistência do pagamento) | `CHECK` (`chk_pagamento_pago_campos`) | Inserção de pagamento `'pago'` com `data_pagamento = NULL`. | Recusado (`check constraint`). | Recusado: `new row for relation "pagamento" violates check constraint "chk_pagamento_pago_campos".` |

---

## 3. Testes de Ativação e Comportamento dos Triggers

Rastreabilidade: **regra de negócio → trigger → teste**

| ID | Tipo | Regra / Requisito | Trigger | Cenário Testado | Resultado Esperado | Resultado Observado |
|---|---|---|---|---|---|---|
| **TT01** | Negativo | **RN03** (Sem overbooking) | `trg_validarReserva` (`BEFORE INSERT OR UPDATE` em `reserva_quarto`) | Alocação de um quarto já reservado num intervalo de datas sobreposto. | Recusado com `RAISE EXCEPTION` (`Overbooking detetado...`). | Recusado: `Overbooking detetado: o quarto 1 já está reservado entre 2026-12-21 e 2026-12-23.` (`validarreserva_function()`). |
| **TT02** | Positivo | **RN03** (Reservas *back-to-back*) | `trg_validarReserva` | Alocação do mesmo quarto com `data_checkin` igual ao `data_checkout` da reserva anterior. | Aceite (`INSERT 0 1`) sem conflito. | Aceite (`INSERT 0 1`, `INSERT 0 1`, `ROLLBACK`). |
| **TT03** | Positivo | **RN03** (Canceladas não ocupam o quarto) | `trg_validarReserva` | Alocação de quarto sobrepondo apenas uma reserva `'cancelada'`. | Aceite (`INSERT 0 1`) sem conflito. | Aceite (`INSERT 0 1`, `INSERT 0 1`, `ROLLBACK`). |
| **TT04** | Negativo | **RD02** (Quarto indisponível) | `trg_validarReserva` | Alocação de quarto em estado `'em_manutencao'` a uma reserva ativa. | Recusado com `RAISE EXCEPTION`. | Recusado: `O quarto 20 não está disponível por encontrar-se em manutenção.` (`validarreserva_function()`). |
| **TT05** | Negativo | **RD05, RD06** (Bloqueio em cancelada) | `trg_gerirPagamento` (`AFTER INSERT OR UPDATE` em `pagamento`) | Registo de pagamento (`'pago'`) associado a uma reserva `'cancelada'`. | Recusado com `RAISE EXCEPTION`. | Recusado: `Não é possível registar pagamentos na reserva 11 porque esta foi cancelada.` (`gerirpagamento_function()`). |
| **TT06** | Negativo | **RD06** (Teto de pagamentos) | `trg_gerirPagamento` | Registo de prestação paga (`99999.99€`) superior ao valor calculado da estadia. | Recusado com `RAISE EXCEPTION`. | Recusado: `Pagamento inválido: total pago (99999.99€) excede o valor calculado da estadia (115.00€).` (`gerirpagamento_function()`).* |
| **TT07** | Positivo | **RD05, RD06** (Confirmação automática) | `trg_gerirPagamento` | Liquidação do valor exato de 1 noite numa reserva `'pendente'` (estadia de 1 noite). | Aceite (`INSERT 0 1`) e `reserva.estado_reserva` atualizado automaticamente para `'confirmada'`. | Aceite (`INSERT 0 1` × 3); consulta devolveu `id_reserva = 68588`, `estado_reserva = confirmada`. |

*\* No terminal do Windows, o símbolo `€` surgiu como `?` na execução original devido à codificação da consola (evitável com `$env:PGCLIENTENCODING = "UTF8"`).*

---

## 4. Testes de Controlo de Acesso

Rastreabilidade: **ator / necessidade de acesso (5.4) → papel e privilégio (7.2) → teste (`sql/7.2.test_access_control.sql`)**

| ID | Tipo | Ator e Necessidade de Acesso | Papel (`ROLE`) / Utilizador | Privilégio Avaliado | Operação Testada | Resultado Esperado | Resultado Observado |
|---|---|---|---|---|---|---|---|
| **T1** | Positivo | Rececionista — consultar reservas do seu hotel | `role_rececionista_porto` (`user_rec_porto`) | `SELECT` em `vw_reservas_porto` | `SELECT * FROM vw_reservas_porto;` | Permitido. | Permitido (devolveu `id_reserva`, `nome_cliente`, `estado_reserva`, `valor_total_reserva`, `total_pago`). |
| **T2** | Positivo | Rececionista — atualizar estado de quartos do seu hotel | `role_rececionista_porto` (`user_rec_porto`) | `UPDATE` em `vw_quartos_porto` | `UPDATE vw_quartos_porto SET estado_manutencao = ...` | Permitido (`UPDATE 1`). | Permitido (`UPDATE 1` na alteração e `UPDATE 1` na reposição). |
| **T3** | Negativo | Rececionista — restrito ao seu hotel | `role_rececionista_porto` (`user_rec_porto`) | Sem acesso à tabela base `quarto` | `SELECT * FROM quarto;` | Recusado (`permission denied for table quarto`). | Recusado: `ERROR: permission denied for table quarto`. |
| **T4** | Negativo | Rececionista — sem acesso a funcionários | `role_rececionista_porto` (`user_rec_porto`) | Sem acesso a `funcionario` / `vw_funcionarios_porto` | `SELECT * FROM funcionario;` / `vw_funcionarios_porto` | Recusado (`permission denied`). | Recusado: `ERROR: permission denied for table funcionario` e `ERROR: permission denied for view vw_funcionarios_porto`. |
| **T5** | Negativo | Rececionista — sem eliminação de histórico | `role_rececionista_porto` (`user_rec_porto`) | Sem `DELETE` em `cliente` | `DELETE FROM cliente ...` | Recusado (`permission denied for table cliente`). | Recusado: `ERROR: permission denied for table cliente`. |
| **T6** | Negativo | Rececionista — sem alteração de tarifas globais | `role_rececionista_porto` (`user_rec_porto`) | Apenas `SELECT` em `tipo_quarto` | `UPDATE tipo_quarto ...` | Recusado (`permission denied for table tipo_quarto`). | Recusado: `ERROR: permission denied for table tipo_quarto`. |
| **T7** | Positivo | Gestor de Hotel — consultar reservas do seu hotel | `role_gestor_hotel_porto` (`user_gestor_porto`) | Herdado de `role_rececionista_porto` | `SELECT * FROM vw_reservas_porto;` | Permitido. | Permitido (devolveu `id_reserva`, `nome_cliente`, `valor_total_reserva`). |
| **T8** | Positivo | Gestor de Hotel — consultar/gerir equipa do seu hotel | `role_gestor_hotel_porto` (`user_gestor_porto`) | `SELECT, INSERT, UPDATE, DELETE` em `vw_funcionarios_porto` | `SELECT * FROM vw_funcionarios_porto;` | Permitido. | Permitido (devolveu `id_funcionario`, `nome`, `cargo`). |
| **T9** | Negativo | Gestor de Hotel — restrito aos funcionários do seu hotel | `role_gestor_hotel_porto` (`user_gestor_porto`) | Sem acesso direto à tabela `funcionario` | `SELECT * FROM funcionario;` | Recusado (`permission denied for table funcionario`). | Recusado: `ERROR: permission denied for table funcionario`. |
| **T10** | Negativo | Gestor de Hotel — sem acesso à faturação de outros hotéis | `role_gestor_hotel_porto` (`user_gestor_porto`) | Sem acesso a `vw_faturacao_mensal_hotel` | `SELECT * FROM vw_faturacao_mensal_hotel;` | Recusado (`permission denied for view vw_faturacao_mensal_hotel`). | Recusado: `ERROR: permission denied for view vw_faturacao_mensal_hotel`. |
| **T11** | Negativo | Gestor de Hotel — sem alteração de estrutura global | `role_gestor_hotel_porto` (`user_gestor_porto`) | Sem `UPDATE` em `tipo_quarto` / `DELETE` em `hotel` | `UPDATE tipo_quarto ...` / `DELETE FROM hotel ...` | Recusado (`permission denied`). | Recusado: `ERROR: permission denied for table tipo_quarto` e `ERROR: permission denied for table hotel`. |
| **T12** | Positivo | Gestor de Cadeia — análise agregada entre hotéis | `role_gestor_cadeia` (`user_gestor_cadeia`) | `SELECT` em `vw_faturacao_mensal_hotel` | `SELECT * FROM vw_faturacao_mensal_hotel;` | Permitido. | Permitido (devolveu `id_hotel`, `nome_hotel`, `ano`, `mes`, `total_reservas_pagas`, `total_transacoes`, `receita_total`). |
| **T13** | Positivo | Gestor de Cadeia — gestão de equipas de toda a cadeia | `role_gestor_cadeia` (`user_gestor_cadeia`) | `SELECT` em `funcionario` | `SELECT * FROM funcionario;` | Permitido. | Permitido (devolveu `id_funcionario`, `id_hotel`, `nome`, `cargo`). |
| **T14** | Positivo | Gestor de Cadeia — gestão de tarifas globais | `role_gestor_cadeia` (`user_gestor_cadeia`) | `UPDATE` em `tipo_quarto` | `UPDATE tipo_quarto ...` (com `ROLLBACK`) | Permitido (`UPDATE 1`). | Permitido (`BEGIN`, `UPDATE 1`, `ROLLBACK`). |
| **T15** | Negativo | Gestor de Cadeia — proteção do esquema (DDL) | `role_gestor_cadeia` (`user_gestor_cadeia`) | Não é proprietário nem superutilizador | `DROP TABLE hotel_servico;` (com `BEGIN ... ROLLBACK`) | Recusado (`must be owner of table hotel_servico`). | Recusado: `BEGIN`, `ERROR: must be owner of table hotel_servico`, `ROLLBACK`. |

---

## 5. Resumo e Conclusão

| Grupo de Testes | Positivos | Negativos | Total | Taxa de Conformidade |
|---|---:|---:|---:|---:|
| Integridade Declarativa (`TI01–TI16`) | 2 | 14 | 16 | 100% |
| Triggers (`TT01–TT07`) | 3 | 4 | 7 | 100% |
| Controlo de Acesso (`T1–T15`) | 7 | 8 | 15 | 100% |
| **Total** | **12** | **26** | **38** | **100%** |

Todos os **38 testes executados** (`TI01–TI16`, `TT01–TT07` e `T1–T15`) apresentaram o resultado esperado, comprovando na prática ambas as cadeias de rastreabilidade:

- **Regra de negócio → mecanismo de integridade → teste:** todas as violações de integridade declarativa (`PK`, `UNIQUE`, `FK`, `ON DELETE RESTRICT`, `NOT NULL`, `CHECK`) e de regras inter-tabelas garantidas por triggers (`trg_validarReserva` e `trg_gerirPagamento`) foram bloqueadas antes da persistência, enquanto os cenários válidos (inserções válidas, reservas *back-to-back*, sobreposição apenas com reserva `'cancelada'` e confirmação automática após liquidação da reserva em `TT07`) foram aceites corretamente.
- **Necessidade de acesso → privilégio → teste:** cada papel (`role_rececionista_porto`, `role_gestor_hotel_porto` e `role_gestor_cadeia`) conseguiu executar apenas as operações autorizadas e foi bloqueado em todas as tentativas não autorizadas, validando o princípio do menor privilégio.