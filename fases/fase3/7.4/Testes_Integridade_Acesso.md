# 7.4. Testes de Integridade e Controlo de Acesso

## 1. Estratégia e Reprodutibilidade

Foram realizados testes **positivos** (operações válidas que devem ser aceites) e **negativos** (violações que devem ser rejeitadas pelo SGBD) aos mecanismos implementados:

- **Integridade declarativa e triggers:** `sql/test_integrity.sql` (corre dentro de `BEGIN; ... ROLLBACK;` usando blocos `DO $$ ... EXCEPTION ... $$`, permitindo executar todos os testes de seguida sem deixar dados residuais após os dados de `seed.sql`).
- **Controlo de acesso (vistas, papéis e privilégios):** `sql/test_access_control.sql` (detalhado na secção 7.2).

---

## 2. Rastreabilidade: Regra de Negócio → Mecanismo de Integridade → Teste

### 2.1. Testes de Integridade Declarativa

| ID | Regra / Propriedade | Mecanismo (`schema.sql`) | Tipo | Descrição do Teste | Resultado Esperado | Resultado Observado |
|---|---|---|---|---|---|---|
| **TI01** | Dados válidos (cliente + reserva + quarto + serviço + pagamento) | `PK`, `FK`, `NOT NULL`, `UNIQUE`, `CHECK` | Positivo | Inserir um cliente válido, uma reserva futura válida para um quarto `'livre_limpo'`, associar o quarto, registar 1 serviço e 1 prestação `'pendente'`. | Todas as inserções aceites sem erro. | *(executar e colar saída do `psql`)* |
| **TI02** | **RN08** (Cargo `gestor_cadeia` sem hotel) | `chk_funcionario_hotel_cargo` | Positivo | Inserir um funcionário com `cargo = 'gestor_cadeia'` e `id_hotel = NULL`. | Inserção aceite. | *(executar e colar saída do `psql`)* |
| **TI03** | Integridade de entidade (`PK` única) | `pk_reserva_quarto` | Negativo | Inserir em `reserva_quarto` um par `(id_reserva, id_quarto)` já existente no `seed.sql`. | Rejeitado (`duplicate key value violates unique constraint` / `SQLSTATE 23505`). | *(executar e colar saída do `psql`)* |
| **TI04** | **RN05** (`NIF` único) | `uq_cliente_nif` | Negativo | Inserir um novo cliente com `nif = '245678901'` (já atribuído a *Ana Ferreira*). | Rejeitado (`unique_violation` / `SQLSTATE 23505`). | *(executar e colar saída do `psql`)* |
| **TI05** | **RN05** (`Doc_Identificacao` único) | `uq_cliente_doc` | Negativo | Inserir um novo cliente com o mesmo `doc_identificacao` de *Ana Ferreira*. | Rejeitado (`unique_violation` / `SQLSTATE 23505`). | *(executar e colar saída do `psql`)* |
| **TI06** | Unicidade composta por hotel (D1) | `UNIQUE (id_hotel, num_quarto)` | Negativo | Inserir um novo quarto no `Hotel UFP Porto` (`id_hotel = 1`) com `num_quarto = '101'`, já existente nesse hotel. | Rejeitado (`unique_violation` / `SQLSTATE 23505`). | *(executar e colar saída do `psql`)* |
| **TI07** | **RN01** (Cliente inexistente) | `fk_reserva_cliente` | Negativo | Inserir uma reserva com `id_cliente = 999999`. | Rejeitado (`foreign_key_violation` / `SQLSTATE 23503`). | *(executar e colar saída do `psql`)* |
| **TI08** | Integridade referencial (`ON DELETE RESTRICT`) | `fk_reserva_cliente` | Negativo | Tentar eliminar (`DELETE`) o cliente *Ana Ferreira* (que possui reservas no histórico). | Rejeitado (`foreign_key_violation` / `SQLSTATE 23503`). | *(executar e colar saída do `psql`)* |
| **TI09** | **RN01** (`NULL` não permitido) | `reserva.id_cliente NOT NULL` | Negativo | Inserir uma reserva com `id_cliente = NULL`. | Rejeitado (`not_null_violation` / `SQLSTATE 23502`). | *(executar e colar saída do `psql`)* |
| **TI10** | `NULL` não permitido em campo obrigatório | `quarto.estado_manutencao NOT NULL` *(ou `cliente.nif NOT NULL`)* | Negativo | Inserir um cliente com `nif = NULL`. | Rejeitado (`not_null_violation` / `SQLSTATE 23502`). | *(executar e colar saída do `psql`)* |
| **TI11** | **RN02** (Check-out > Check-in) | `chk_reserva_datas` | Negativo | Inserir uma reserva com `data_checkout = data_checkin` (0 noites). | Rejeitado (`check_violation` / `SQLSTATE 23514`). | *(executar e colar saída do `psql`)* |
| **TI12** | **RN06** (Valor monetário inválido) | `chk_pagamento_valor` | Negativo | Inserir uma prestação em `pagamento` com `valor_prestacao = -50.00` (e testar também `0.00`, conforme definição `> 0` de 6.3). | Rejeitado (`check_violation` / `SQLSTATE 23514`). | *(executar e colar saída do `psql`)* |
| **TI13** | **RN07** / Domínio de método de pagamento | `chk_pagamento_metodo` | Negativo | Inserir pagamento com `metodo_pagamento = 'criptomoeda'`. | Rejeitado (`check_violation` / `SQLSTATE 23514`). | *(executar e colar saída do `psql`)* |
| **TI14** | **RN08** (`gestor_cadeia` com hotel) | `chk_funcionario_hotel_cargo` | Negativo | Inserir funcionário com `cargo = 'gestor_cadeia'` e `id_hotel = 1`. | Rejeitado (`check_violation` / `SQLSTATE 23514`). | *(executar e colar saída do `psql`)* |
| **TI15** | **RN08** (`rececionista` sem hotel) | `chk_funcionario_hotel_cargo` | Negativo | Inserir funcionário com `cargo = 'rececionista'` e `id_hotel = NULL`. | Rejeitado (`check_violation` / `SQLSTATE 23514`). | *(executar e colar saída do `psql`)* |
| **TI16** | Regra condicional de pagamento | `CHECK (estado_pagamento = 'pendente' OR (data_pagamento IS NOT NULL AND metodo_pagamento IS NOT NULL))` | Negativo | Inserir pagamento com `estado_pagamento = 'pago'`, `data_pagamento = NULL` e `metodo_pagamento = 'mbway'`. | Rejeitado (`check_violation` / `SQLSTATE 23514`). | *(executar e colar saída do `psql`)* |

*(Nota sobre TI06: o mesmo `num_quarto = '101'` já existe nos hotéis 1, 2 e 3 no `seed.sql`, servindo igualmente como teste positivo da regra D1.)*

### 2.2. Testes de Ativação e Comportamento dos Triggers

| ID | Regra / Propriedade | Mecanismo (`triggers.sql`) | Tipo | Descrição do Teste | Resultado Esperado | Resultado Observado |
|---|---|---|---|---|---|---|
| **TT01** | **RN03** (Prevenção de *overbooking*) | `trg_validarReserva` (`BEFORE INSERT OR UPDATE` em `reserva_quarto`) | Negativo | Criar reserva `'confirmada'` para um intervalo que se sobrepõe a uma reserva ativa existente no mesmo quarto (ex.: Porto `102`, reserva R8) e tentar associar o quarto. | Rejeitado com `RAISE EXCEPTION` (`P0001`). | *(executar e colar saída do `psql`)* |
| **TT02** | **RN03** (Reservas *back-to-back*) | `trg_validarReserva` | Positivo | Associar um quarto a uma nova reserva cujo `data_checkin` coincide exatamente com o `data_checkout` de uma reserva ativa anterior no mesmo quarto. | Aceite sem conflito (`existente.data_checkout > nova.data_checkin` é falso). | *(executar e colar saída do `psql`)* |
| **TT03** | **RN03** (Canceladas não ocupam o quarto) | `trg_validarReserva` | Positivo | Associar o mesmo quarto a uma nova reserva com datas sobrepostas a uma reserva existente com `estado_reserva = 'cancelada'` (conforme caso R2/R3 do `seed.sql`). | Aceite sem conflito. | *(executar e colar saída do `psql`)* |
| **TT04** | Quarto indisponível (`em_manutencao`) | `trg_validarReserva` | Negativo | Tentar associar o quarto `102` do `Hotel UFP Lisboa` (`estado_manutencao = 'em_manutencao'`) a uma nova reserva ativa. | Rejeitado com `RAISE EXCEPTION` (`P0001`). | *(executar e colar saída do `psql`)* |
| **TT05** | Pagamento em reserva `'cancelada'` | `trg_gerirPagamento` (`AFTER INSERT OR UPDATE` em `pagamento`) | Negativo | Tentar inserir uma prestação para a reserva R2 (`estado_reserva = 'cancelada'`). | Rejeitado com `RAISE EXCEPTION` (`P0001`). | *(executar e colar saída do `psql`)* |
| **TT06** | Teto de pagamentos (excesso) | `trg_gerirPagamento` | Negativo | Inserir/liquidar uma prestação cujo total pago (`SUM`) ultrapasse o valor total calculado da estadia (noites × `preco_noite` + serviços). | Rejeitado com `RAISE EXCEPTION` (`P0001`). | *(executar e colar saída do `psql`)* |
| **TT07** | Confirmação automática de reserva | `trg_gerirPagamento` | Positivo | Numa reserva `'pendente'` com quarto associado, registar/atualizar a última prestação para `estado_pagamento = 'pago'` igualando exatamente o valor total da estadia. | Inserção/atualização aceite e `reserva.estado_reserva` alterado automaticamente para `'confirmada'`. | *(executar e colar saída do `psql`)* |

---

## 3. Rastreabilidade: Necessidade de Acesso → Privilégio → Teste

Os testes de controlo de acesso estão implementados em `sql/test_access_control.sql` e documentados integralmente na **secção 7.2 (`Vistas_e_Controlo_Acesso.md`, testes T1–T15)**. Apresenta-se aqui a síntese rastreável:

| ID (7.2) | Ator / `ROLE` (`USER`) | Necessidade de Acesso (Fase 1) | Privilégio Testado | Operação | Resultado Esperado | Resultado Observado |
|---|---|---|---|---|---|---|
| **T1** | `role_rececionista_porto` (`user_rec_porto`) | Consultar reservas do seu hotel | `SELECT` em `vw_reservas_porto` | `SELECT` na vista | Permitido | *(executar e colar saída)* |
| **T2** | `role_rececionista_porto` (`user_rec_porto`) | Gerir estado dos quartos do seu hotel | `UPDATE` em `vw_quartos_porto` | `UPDATE estado_manutencao` | Permitido | *(executar e colar saída)* |
| **T3** | `role_rececionista_porto` (`user_rec_porto`) | Restrito ao hotel afeto | Sem privilégio em `quarto` | `SELECT` direto em `quarto` | Recusado (`permission denied`) | *(executar e colar saída)* |
| **T4** | `role_rececionista_porto` (`user_rec_porto`) | Sem acesso a dados de RH | Sem privilégio em `funcionario` / `vw_funcionarios_porto` | `SELECT` | Recusado (`permission denied`) | *(executar e colar saída)* |
| **T5** | `role_rececionista_porto` (`user_rec_porto`) | Preservar histórico de clientes | Sem `DELETE` em `cliente` | `DELETE FROM cliente` | Recusado (`permission denied`) | *(executar e colar saída)* |
| **T6** | `role_rececionista_porto` (`user_rec_porto`) | Catálogo global só de leitura | Sem `UPDATE` em `tipo_quarto` | `UPDATE tipo_quarto` | Recusado (`permission denied`) | *(executar e colar saída)* |
| **T7** | `role_gestor_hotel_porto` (`user_gestor_porto`) | Herança operacional do seu hotel | `SELECT` herdado em `vw_reservas_porto` | `SELECT` na vista | Permitido | *(executar e colar saída)* |
| **T8** | `role_gestor_hotel_porto` (`user_gestor_porto`) | Gerir equipa do seu hotel | `SELECT` em `vw_funcionarios_porto` | `SELECT` na vista | Permitido | *(executar e colar saída)* |
| **T9** | `role_gestor_hotel_porto` (`user_gestor_porto`) | Restrito aos colaboradores do seu hotel | Sem privilégio direto em `funcionario` | `SELECT` em `funcionario` | Recusado (`permission denied`) | *(executar e colar saída)* |
| **T10** | `role_gestor_hotel_porto` (`user_gestor_porto`) | Sem visão global de faturação | Sem privilégio em `vw_faturacao_mensal_hotel` | `SELECT` na vista | Recusado (`permission denied`) | *(executar e colar saída)* |
| **T11** | `role_gestor_hotel_porto` (`user_gestor_porto`) | Sem alterar tarifas globais nem apagar hotéis | Sem `UPDATE` em `tipo_quarto` / `DELETE` em `hotel` | `UPDATE` / `DELETE` | Recusado (`permission denied`) | *(executar e colar saída)* |
| **T12** | `role_gestor_cadeia` (`user_gestor_cadeia`) | Análise agregada entre hotéis | `SELECT` em `vw_faturacao_mensal_hotel` | `SELECT` na vista | Permitido | *(executar e colar saída)* |
| **T13** | `role_gestor_cadeia` (`user_gestor_cadeia`) | Gestão de RH em toda a cadeia | `SELECT` em `funcionario` | `SELECT` na tabela | Permitido | *(executar e colar saída)* |
| **T14** | `role_gestor_cadeia` (`user_gestor_cadeia`) | Gestão global de dados | `UPDATE` em `tipo_quarto` | `UPDATE` (`BEGIN ... ROLLBACK`) | Permitido | *(executar e colar saída)* |
| **T15** | `role_gestor_cadeia` (`user_gestor_cadeia`) | Não alterar estrutura do esquema | Não é owner das tabelas | `DROP TABLE hotel_servico` | Recusado (`must be owner`) | *(executar e colar saída)* |

---

## 4. Como Executar

```bash
psql -U postgres -d hotel_db -v ON_ERROR_STOP=1 -f sql/6.3.schema.sql
psql -U postgres -d hotel_db -v ON_ERROR_STOP=1 -f sql/6.4.seed.sql
psql -U postgres -d hotel_db -v ON_ERROR_STOP=1 -f sql/7.3.triggers.sql
psql -U postgres -d hotel_db -v ON_ERROR_STOP=1 -f sql/7.2.views_roles.sql

psql -U postgres -d hotel_db -f sql/7.4.test_integrity.sql

psql -U postgres -d hotel_db -f sql/7.2.test_access_control.sql
```