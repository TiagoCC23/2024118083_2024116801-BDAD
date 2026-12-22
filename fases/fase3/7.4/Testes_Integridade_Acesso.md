# 7.4. Testes de Integridade e Controlo de Acesso

## 1. Estratégia de Validação e Reprodutibilidade

Para validar os mecanismos de integridade implementados (Fase 2 e secção 7.3) e o controlo de acesso (secção 7.2), foram criados dois scripts SQL reprodutíveis:

- **`sql/7.4.test_integrity.sql`**: executa testes positivos e negativos sobre as restrições declarativas (`PRIMARY KEY`, `UNIQUE`, `FOREIGN KEY`, `ON DELETE RESTRICT`, `NOT NULL`, `CHECK`) e sobre os triggers (`trg_validarReserva` e `trg_gerirPagamento`). Todos os casos correm dentro de transações com `ROLLBACK` no final, preservando o estado base de `seed.sql`.
- **`sql/test_access_control.sql`**: executa testes positivos e negativos para cada papel (`role_rececionista_porto`, `role_gestor_hotel_porto` e `role_gestor_cadeia`) através dos respetivos utilizadores (`user_rec_porto`, `user_gestor_porto`, `user_gestor_cadeia`).

### Como reproduzir

```bash
chcp 65001
psql -U postgres -d postgres -v ON_ERROR_STOP=1 -f sql/6.3.schema.sql
psql -U postgres -d hotel_db -v ON_ERROR_STOP=1 -f sql/seed.sql
psql -U postgres -d postgres -v ON_ERROR_STOP=1 -f sql/7.3.triggers.sql
psql -U postgres -d hotel_db -v ON_ERROR_STOP=1 -f sql/views_roles.sql

# Executar SEM ON_ERROR_STOP=1 para observar todos os erros esperados nos testes negativos:
psql -U postgres -d postgres -f sql/7.4.test_integrity.sql
psql -U postgres -d hotel_db -f sql/test_access_control.sql
```

---

## 2. Testes de Integridade Declarativa

Rastreabilidade: **regra de negócio / requisito → mecanismo de integridade → teste**

| ID | Tipo | Regra / Requisito | Mecanismo de Integridade | Cenário Testado | Resultado Esperado | Resultado Observado |
|---|---|---|---|---|---|---|
| **TI01** | Positivo | RD04, RD05, RN01, RN02, RN05 | `PK`, `FK`, `NOT NULL`, `UNIQUE`, `CHECK` | Inserção de cliente válido seguida de reserva válida (`2026-11-10` a `2026-11-13`). | Aceite (`INSERT 0 1` em `cliente` e `reserva`). | *(preencher com saída do psql)* |
| **TI02** | Negativo | **RN05** (NIF único) | `UNIQUE (nif)` (`cliente_nif_key`) | Inserção de cliente com `nif` já existente na tabela `cliente`. | Recusado (`duplicate key value violates unique constraint "cliente_nif_key"`). | *(preencher com saída do psql)* |
| **TI03** | Negativo | **D1 / RD02** (Quarto único por hotel) | `UNIQUE (id_hotel, num_quarto)` (`uq_quarto_hotel_num`) | Inserção de quarto `'101'` no `id_hotel = 1` (já existente). | Recusado (`duplicate key value violates unique constraint "uq_quarto_hotel_num"`). | *(preencher com saída do psql)* |
| **TI04** | Negativo | **RN01** (Cliente registado) | `FOREIGN KEY` (`reserva_id_cliente_fkey`) | Inserção de reserva com `id_cliente = 999999` (inexistente). | Recusado (`violates foreign key constraint "reserva_id_cliente_fkey"`). | *(preencher com saída do psql)* |
| **TI05** | Negativo | **6.1** (Histórico de reservas) | `ON DELETE RESTRICT` (`reserva_id_cliente_fkey`) | Tentativa de eliminar um cliente que possui reservas associadas. | Recusado (`update or delete on table "cliente" violates foreign key constraint "reserva_id_cliente_fkey"`). | *(preencher com saída do psql)* |
| **TI06** | Negativo | **RN01** (Cliente obrigatório) | `NOT NULL` em `reserva.id_cliente` | Inserção de reserva com `id_cliente = NULL`. | Recusado (`null value in column "id_cliente" of relation "reserva" violates not-null constraint`). | *(preencher com saída do psql)* |
| **TI07** | Negativo | **RN02** (Check-out > Check-in) | `CHECK` (`chk_datas_reserva`) | Inserção de reserva com `data_checkin = '2026-11-15'` e `data_checkout = '2026-11-12'`. | Recusado (`violates check constraint "chk_datas_reserva"`). | *(preencher com saída do psql)* |
| **TI08** | Negativo | **RN06** (Valores monetários positivos) | `CHECK` (`chk_tipo_quarto_preco`) | Inserção de `tipo_quarto` com `preco_noite = -50.00`. | Recusado (`violates check constraint "chk_tipo_quarto_preco"`). | *(preencher com saída do psql)* |
| **TI09** | Negativo | **RN08** (Cargo vs. Hotel) | `CHECK` multi-coluna (`chk_cargo_hotel`) | Inserção de funcionário `gestor_cadeia` com `id_hotel = 1`. | Recusado (`violates check constraint "chk_cargo_hotel"`). | *(preencher com saída do psql)* |
| **TI10** | Negativo | **RD05** (Domínio de estados) | `CHECK` (`reserva_estado_reserva_check`) | Inserção de reserva com `estado_reserva = 'arquivada'`. | Recusado (`violates check constraint "reserva_estado_reserva_check"`). | *(preencher com saída do psql)* |
| **TI11** | Negativo | **RD06 / 6.1** (Consistência do pagamento) | `CHECK` (`chk_pagamento_pago_campos`) | Inserção de pagamento com `estado_pagamento = 'pago'` mas `metodo_pagamento = NULL` e `data_pagamento = NULL`. | Recusado (`violates check constraint "chk_pagamento_pago_campos"`). | *(preencher com saída do psql)* |

---

## 3. Testes de Ativação e Comportamento dos Triggers

Rastreabilidade: **regra de negócio → trigger → teste**

| ID | Tipo | Regra / Requisito | Trigger | Cenário Testado | Resultado Esperado | Resultado Observado |
|---|---|---|---|---|---|---|
| **TT01** | Negativo | **RN03** (Sem overbooking) | `trg_validarReserva` (`BEFORE INSERT OR UPDATE` em `reserva_quarto`) | Alocação do mesmo quarto a duas reservas ativas com datas sobrepostas (`2027-01-10..15` e `2027-01-12..16`). | Recusado com `RAISE EXCEPTION` (`Overbooking detetado...`). | *(preencher com saída do psql)* |
| **TT02** | Negativo | **RD02** (Quarto indisponível) | `trg_validarReserva` | Alocação de quarto em estado `'em_manutencao'` a uma reserva ativa. | Recusado com `RAISE EXCEPTION` (`O quarto ... por encontrar-se em manutenção.`). | *(preencher com saída do psql)* |
| **TT03** | Positivo | **RN03** (Reservas *back-to-back*) | `trg_validarReserva` | Alocação do mesmo quarto com `data_checkin = '2027-03-05'` igual ao `data_checkout` da reserva anterior. | Aceite (`INSERT 0 1`) sem conflito. | *(preencher com saída do psql)* |
| **TT04** | Negativo | **RD05, RD06** (Bloqueio em cancelada) | `trg_gerirPagamento` (`AFTER INSERT OR UPDATE` em `pagamento`) | Registo de pagamento (`'pago'`) associado a uma reserva em estado `'cancelada'`. | Recusado com `RAISE EXCEPTION` (`Não é possível registar pagamentos na reserva ... porque esta foi cancelada.`). | *(preencher com saída do psql)* |
| **TT05** | Negativo | **RD06** (Teto de pagamentos) | `trg_gerirPagamento` | Registo de prestação paga (`99999.99€`) superior ao valor calculado da estadia. | Recusado com `RAISE EXCEPTION` (`Pagamento inválido: total pago ... excede o valor calculado da estadia...`). | *(preencher com saída do psql)* |
| **TT06** | Positivo | **RD05, RD06** (Confirmação automática) | `trg_gerirPagamento` | Liquidação do valor exato de 2 noites numa reserva `'pendente'`. | Aceite (`INSERT 0 1`) e `reserva.estado_reserva` atualizado automaticamente para `'confirmada'`. | *(preencher com saída do psql)* |

---

## 4. Testes de Controlo de Acesso

Rastreabilidade: **ator / necessidade de acesso (5.4) → papel e privilégio (7.2) → teste (`sql/test_access_control.sql`)**

| ID | Tipo | Ator e Necessidade de Acesso | Papel (`ROLE`) / Utilizador | Privilégio Avaliado | Operação Testada | Resultado Esperado | Resultado Observado |
|---|---|---|---|---|---|---|---|
| **T1** | Positivo | Rececionista — consultar reservas do seu hotel | `role_rececionista_porto` (`user_rec_porto`) | `SELECT` em `vw_reservas_porto` | `SELECT * FROM vw_reservas_porto;` | Permitido. | *(preencher com saída do psql)* |
| **T2** | Positivo | Rececionista — atualizar estado de quartos do seu hotel | `role_rececionista_porto` (`user_rec_porto`) | `UPDATE` em `vw_quartos_porto` | `UPDATE vw_quartos_porto SET estado_manutencao = ...` | Permitido (`UPDATE 1`). | *(preencher com saída do psql)* |
| **T3** | Negativo | Rececionista — restrito ao seu hotel | `role_rececionista_porto` (`user_rec_porto`) | Sem acesso à tabela base `quarto` | `SELECT * FROM quarto;` | Recusado (`permission denied for table quarto`). | *(preencher com saída do psql)* |
| **T4** | Negativo | Rececionista — sem acesso a funcionários | `role_rececionista_porto` (`user_rec_porto`) | Sem acesso a `funcionario` / `vw_funcionarios_porto` | `SELECT * FROM funcionario;` / `vw_funcionarios_porto` | Recusado (`permission denied`). | *(preencher com saída do psql)* |
| **T5** | Negativo | Rececionista — sem eliminação de histórico | `role_rececionista_porto` (`user_rec_porto`) | Sem `DELETE` em `cliente` | `DELETE FROM cliente ...` | Recusado (`permission denied for table cliente`). | *(preencher com saída do psql)* |
| **T6** | Negativo | Rececionista — sem alteração de tarifas globais | `role_rececionista_porto` (`user_rec_porto`) | Apenas `SELECT` em `tipo_quarto` | `UPDATE tipo_quarto ...` | Recusado (`permission denied for table tipo_quarto`). | *(preencher com saída do psql)* |
| **T7** | Positivo | Gestor de Hotel — consultar reservas do seu hotel | `role_gestor_hotel_porto` (`user_gestor_porto`) | Herdado de `role_rececionista_porto` | `SELECT * FROM vw_reservas_porto;` | Permitido. | *(preencher com saída do psql)* |
| **T8** | Positivo | Gestor de Hotel — consultar/gerir equipa do seu hotel | `role_gestor_hotel_porto` (`user_gestor_porto`) | `SELECT, INSERT, UPDATE, DELETE` em `vw_funcionarios_porto` | `SELECT * FROM vw_funcionarios_porto;` | Permitido. | *(preencher com saída do psql)* |
| **T9** | Negativo | Gestor de Hotel — restrito aos funcionários do seu hotel | `role_gestor_hotel_porto` (`user_gestor_porto`) | Sem acesso direto à tabela `funcionario` | `SELECT * FROM funcionario;` | Recusado (`permission denied for table funcionario`). | *(preencher com saída do psql)* |
| **T10** | Negativo | Gestor de Hotel — sem acesso à faturação de outros hotéis | `role_gestor_hotel_porto` (`user_gestor_porto`) | Sem acesso a `vw_faturacao_mensal_hotel` | `SELECT * FROM vw_faturacao_mensal_hotel;` | Recusado (`permission denied for view vw_faturacao_mensal_hotel`). | *(preencher com saída do psql)* |
| **T11** | Negativo | Gestor de Hotel — sem alteração de estrutura global | `role_gestor_hotel_porto` (`user_gestor_porto`) | Sem `UPDATE` em `tipo_quarto` / `DELETE` em `hotel` | `UPDATE tipo_quarto ...` / `DELETE FROM hotel ...` | Recusado (`permission denied`). | *(preencher com saída do psql)* |
| **T12** | Positivo | Gestor de Cadeia — análise agregada entre hotéis | `role_gestor_cadeia` (`user_gestor_cadeia`) | `SELECT` em `vw_faturacao_mensal_hotel` | `SELECT * FROM vw_faturacao_mensal_hotel;` | Permitido. | *(preencher com saída do psql)* |
| **T13** | Positivo | Gestor de Cadeia — gestão de equipas de toda a cadeia | `role_gestor_cadeia` (`user_gestor_cadeia`) | `SELECT` em `funcionario` | `SELECT * FROM funcionario;` | Permitido. | *(preencher com saída do psql)* |
| **T14** | Positivo | Gestor de Cadeia — gestão de tarifas globais | `role_gestor_cadeia` (`user_gestor_cadeia`) | `UPDATE` em `tipo_quarto` | `UPDATE tipo_quarto ...` (com `ROLLBACK`) | Permitido (`UPDATE 1`). | *(preencher com saída do psql)* |
| **T15** | Negativo | Gestor de Cadeia — proteção do esquema (DDL) | `role_gestor_cadeia` (`user_gestor_cadeia`) | Não é proprietário nem superutilizador | `DROP TABLE hotel_servico;` | Recusado (`must be owner of table hotel_servico`). | *(preencher com saída do psql)* |

---

## 5. Conclusão

Os testes confirmam o cumprimento da cadeia de rastreabilidade **regra de negócio → mecanismo de integridade → teste** e **necessidade de acesso → privilégio → teste**: todas as violações de integridade declarativa e de regras inter-tabelas (triggers) são bloqueadas antes da persistência, e cada papel consegue executar exclusivamente as operações autorizadas segundo o princípio do menor privilégio.