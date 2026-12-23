# 7.3. Integridade e Triggers

Para garantir a consistência dos dados da cadeia de hotéis, as regras de negócio foram divididas em dois grupos: aquelas que o SGBD garante nativamente através de **restrições declarativas** na definição das tabelas, e aquelas que exigem **mecanismos procedimentais (`triggers`)** por envolverem validações entre múltiplas linhas ou tabelas distintas.

---

## 1. Regras Garantidas por Restrições Declarativas

Sempre que uma regra pode ser validada isoladamente sobre os atributos da própria linha ou através de ligações referenciais diretas, optamos por restrições declarativas no `6.3.schema.sql` (evitando o uso desnecessário de triggers):

| Mecanismo | Exemplos Aplicados no Esquema (`6.3.schema.sql`) | Regra de Negócio Garantida |
| :--- | :--- | :--- |
| **`PRIMARY KEY`** | `id_hotel`, `id_quarto`, `id_reserva`, `id_cliente`, `id_pagamento` | Identificação única e não nula de cada entidade. |
| **`FOREIGN KEY`** | `reserva(id_cliente) -> cliente`, `reserva_quarto(id_quarto) -> quarto` | Impede associações a clientes, quartos ou reservas inexistentes. |
| **`UNIQUE`** | `cliente(nif)`, `cliente(email)`, `quarto(id_hotel, num_quarto)` | Evita clientes duplicados e impede dois quartos com o mesmo número no mesmo hotel. |
| **`NOT NULL`** | `data_checkin`, `data_checkout`, `valor_prestacao`, `estado_reserva` | Obriga ao preenchimento dos dados essenciais para o funcionamento operacional. |
| **`CHECK`** | `data_checkout > data_checkin`, `valor_prestacao > 0`, `preco_aplicado > 0`, domínios `IN (...)` | Garante estadias de pelo menos 1 noite, impede valores monetários negativos e restringe estados a valores válidos. |

---

## 2. Regras que Exigem Triggers

Uma restrição `CHECK` apenas consegue avaliar os valores da **própria linha** que está a ser inserida ou atualizada naquela tabela. Quando uma regra de negócio exige **consultar outras linhas da mesma tabela ou cruzar dados de tabelas diferentes**, as restrições declarativas elementares deixam de ser suficientes.

### Trigger 1: Prevenção de *Overbooking*, Disponibilidade e Mesmo Hotel (`trg_validarReserva`)

* **Tabela e Evento:** `BEFORE INSERT OR UPDATE` na tabela `reserva_quarto`.
* **Por que razão um `CHECK` ou `UNIQUE` não basta:**
  1. Um `UNIQUE (id_quarto, id_reserva)` apenas impede que o mesmo quarto seja associado duas vezes à **mesma** reserva, mas não impede que o mesmo quarto seja associado a **duas reservas diferentes** em datas sobrepostas.
  2. As datas (`data_checkin`, `data_checkout`) e o `estado_reserva` residem na tabela `reserva`, enquanto o `estado_manutencao` e o `id_hotel` residem na tabela `quarto` — logo, a validação exige cruzar `reserva_quarto`, `quarto` e `reserva`.
* **Comportamento:**
  * Consulta a tabela `quarto` e bloqueia a operação (`RAISE EXCEPTION`) se o quarto estiver com `estado_manutencao = 'em_manutencao'` (domínio: `{'livre_limpo', 'em_limpeza', 'em_manutencao'}`).
  * Verifica se já existem outros quartos associados à mesma reserva e bloqueia se pertencerem a um `id_hotel` diferente.
  * Consulta a tabela `reserva` (ignorando apenas se a própria reserva estiver `'cancelada'`) e verifica se já existe outra reserva ativa (`'pendente'`, `'confirmada'` ou `'concluida'` — **RN03**) para o mesmo `id_quarto` cujo intervalo de datas intersete a nova reserva (`existente.data_checkin < nova.data_checkout AND existente.data_checkout > nova.data_checkin`). Caso exista conflito, aborta a operação antes da escrita.

### Trigger 2: Capacidade Máxima da Reserva — RN04 (`trg_validarCapacidadeReserva` e `trg_validarCapacidadeAlteracaoReserva`)

* **Tabelas e Eventos:**
  * `CONSTRAINT TRIGGER ... AFTER INSERT OR UPDATE OR DELETE ON reserva_quarto DEFERRABLE INITIALLY DEFERRED`
  * `CONSTRAINT TRIGGER ... AFTER UPDATE OF num_hospedes, estado_reserva ON reserva DEFERRABLE INITIALLY DEFERRED`
* **Por que razão é `DEFERRABLE INITIALLY DEFERRED`:**
  * Numa reserva com vários quartos (ex.: 4 hóspedes distribuídos por 2 quartos duplos), validar imediatamente após a inserção do primeiro quarto falharia de forma indevida (`2 < 4`). Ao adiar a validação para o final da transação (`COMMIT` ou `SET CONSTRAINTS ALL IMMEDIATE`), o PostgreSQL soma a capacidade de todos os quartos da reserva antes de aprovar ou rejeitar a operação.
* **Comportamento:**
  * Ignora reservas apagadas (ex.: `ON DELETE CASCADE`) ou com estado `'cancelada'`.
  * Soma `tipo_quarto.capacidade_maxima` de todos os quartos em `reserva_quarto` para a reserva e aborta (`RAISE EXCEPTION`) caso `reserva.num_hospedes` exceda essa capacidade total.

### Trigger 3: Consistência entre Serviços da Reserva e Catálogo do Hotel (`trg_validarServicoHotel`)

* **Tabela e Evento:** `BEFORE INSERT OR UPDATE` na tabela `reserva_servico`.
* **Por que razão um `CHECK` ou FK simples não basta:**
  * A tabela `reserva_servico` relaciona `id_reserva` com `id_servico`, mas não guarda `id_hotel`. Validar que um serviço existe no catálogo `hotel_servico` do hotel correto exige descobrir primeiro o `id_hotel` da reserva através de `reserva_quarto` e `quarto`.
* **Comportamento:**
  * Obtém o `id_hotel` da reserva a partir dos quartos associados (garantidamente pertencentes ao mesmo hotel pelo Trigger 1); se a reserva ainda não tiver quartos, rejeita com `RAISE EXCEPTION`.
  * Verifica se o par `(id_hotel, id_servico)` existe em `hotel_servico` e aborta a inserção/atualização caso o serviço não esteja disponível nesse hotel.

### Trigger 4: Controlo de Teto de Pagamentos e Confirmação Automática (`trg_gerirPagamento`)

* **Tabela e Evento:** `AFTER INSERT OR UPDATE` na tabela `pagamento`.
* **Por que razão um `CHECK` não basta:**
  1. Como uma reserva pode ser liquidada em várias prestações, validar se o valor acumulado pago ultrapassa o valor total da estadia exige agregar (`SUM`) múltiplas linhas da tabela `pagamento` e comparar com um valor calculado dinamicamente a partir das tabelas `reserva`, `reserva_quarto`, `quarto`, `tipo_quarto` e `reserva_servico`.
  2. Além da validação, a regra exige propagação automática de estado entre tabelas: assim que a soma das prestações pagas iguala o valor total da estadia, a reserva deve passar automaticamente de `'pendente'` para `'confirmada'`.
* **Comportamento:**
  * Impede o registo de pagamentos com `estado_pagamento = 'pago'` numa reserva `'cancelada'` (permitindo eventuais atualizações para estados não pagos, como estornos).
  * Calcula o valor total da estadia dinamicamente a partir de `tipo_quarto.preco_noite * noites + reserva_servico`.
  * Soma todas as prestações com `estado_pagamento = 'pago'` da reserva e aborta (`RAISE EXCEPTION`) se o total exceder o valor total calculado da estadia.
  * Atualiza automaticamente `reserva.estado_reserva` para `'confirmada'` quando `total_pago` iguala o valor total da estadia e a reserva se encontra `'pendente'`.

---

## 3. Casos de Teste Realizados

Para validar o funcionamento dos triggers, foram executados no script `sql/7.3.test_triggers.sql` os seguintes cenários (todos isolados em `BEGIN ... ROLLBACK`):

1. **Teste de *Overbooking* (Bloqueio esperado):** Tentativa de associar a uma nova reserva um quarto já ocupado num intervalo de datas sobreposto $\rightarrow$ **Rejeitado** pelo `trg_validarReserva` com `RAISE EXCEPTION`.
2. **Teste de Quarto em Manutenção (Bloqueio esperado):** Tentativa de associar um quarto com `estado_manutencao = 'em_manutencao'` a uma reserva $\rightarrow$ **Rejeitado** pelo `trg_validarReserva` com `RAISE EXCEPTION`.
3. **Teste *Back-to-Back* (Sucesso esperado):** Associação de um quarto com check-in no exato dia de check-out da reserva anterior $\rightarrow$ **Aceite** sem conflito (`r.data_checkout > v_checkin` é falso).
4. **Teste de Excesso de Pagamento (Bloqueio esperado):** Inserção de uma prestação cujo somatório ultrapassa `valor_total_estadia` $\rightarrow$ **Rejeitado** pelo `trg_gerirPagamento` com `RAISE EXCEPTION`.
5. **Teste de Confirmação Automática (Sucesso esperado):** Liquidação da última prestação em falta de uma reserva `'pendente'` $\rightarrow$ **Aceite** e estado da reserva atualizado automaticamente para `'confirmada'`.
6. **Teste de Capacidade Insuficiente — RN04 (Bloqueio esperado):** Reserva com `num_hospedes = capacidade_maxima + 1` para um único quarto $\rightarrow$ **Rejeitado** pelo `trg_validarCapacidadeReserva` no `SET CONSTRAINTS ALL IMMEDIATE`.
7. **Teste de Múltiplos Quartos — RN04 (Sucesso esperado):** Reserva com `num_hospedes` igual à soma da capacidade de dois quartos do mesmo hotel $\rightarrow$ **Aceite** no `SET CONSTRAINTS ALL IMMEDIATE` (valida o comportamento `DEFERRABLE INITIALLY DEFERRED`).
8. **Teste de Quartos de Hotéis Diferentes (Bloqueio esperado):** Tentativa de associar à mesma reserva dois quartos pertencentes a hotéis distintos $\rightarrow$ **Rejeitado** pelo `trg_validarReserva` com `RAISE EXCEPTION`.
9. **Teste de Serviço Indisponível no Hotel (Bloqueio esperado):** Tentativa de associar a uma reserva um serviço ausente em `hotel_servico` para o hotel dessa reserva $\rightarrow$ **Rejeitado** pelo `trg_validarServicoHotel` com `RAISE EXCEPTION`.