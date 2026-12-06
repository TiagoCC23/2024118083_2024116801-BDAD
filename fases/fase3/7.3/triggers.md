# 7.3. Integridade e Triggers

Para garantir a consistência dos dados da cadeia de hoteis, as regras de negócio foram divididas em dois grupos: aquelas que o SGBD garante nativamente através de **restrições declarativas** na definição das tabelas, e aquelas que exigem **mecanismos procedimentais (`triggers`)** por envolverem validações entre múltiplas linhas ou tabelas distintas.

---

## 1. Regras Garantidas por Restrições Declarativas

Sempre que uma regra pode ser validada isoladamente sobre os atributos da própria linha ou através de ligações referenciais diretas, optamos por restrições declarativas no `schema.sql` (evitando o uso desnecessária de triggers):

| Mecanismo | Exemplos Aplicados no Esquema (`schema.sql`) | Regra de Negócio Garantida |
| :--- | :--- | :--- |
| **`PRIMARY KEY`** | `id_hotel`, `id_quarto`, `id_reserva`, `id_cliente`, `id_pagamento` | Identificação única e não nula de cada entidade. |
| **`FOREIGN KEY`** | `reserva(id_cliente) -> cliente`, `reserva_quarto(id_quarto) -> quarto` | Impede associações a clientes, quartos ou reservas inexistentes. |
| **`UNIQUE`** | `cliente(nif)`, `cliente(email)`, `quarto(id_hotel, num_quarto)` | Evita clientes duplicados e impede dois quartos com o mesmo número no mesmo hotel. |
| **`NOT NULL`** | `data_checkin`, `data_checkout`, `valor_prestacao`, `estado_reserva` | Obriga ao preenchimento dos dados essenciais para o funcionamento operacional. |
| **`CHECK`** | `data_checkout > data_checkin`, `valor_prestacao > 0`, `preco_aplicado >= 0`, domínios `IN (...)` | Garante estadias de pelo menos 1 noite, impede valores monetários negativos e restringe estados a valores válidos. |

---

## 2. Regras que Exigem Triggers

Uma restrição `CHECK` apenas consegue avaliar os valores da **própria linha** que está a ser inserida ou atualizada naquela tabela. Quando uma regra de negócio exige **consultar outras linhas da mesma tabela ou cruzar dados de tabelas diferentes**, as restrições declarativas elementares deixam de ser suficientes.

### Trigger 1: Prevenção de *Overbooking* e Alocação de Quartos Indisponíveis (`trg_validarReserva`)

* **Tabela e Evento:** `BEFORE INSERT OR UPDATE` na tabela `reserva_quarto`.
* **Por que razão um `CHECK` ou `UNIQUE` não basta:**
  1. Um `UNIQUE (id_quarto, id_reserva)` apenas impede que o mesmo quarto seja associado duas vezes à **mesma** reserva, mas não impede que o mesmo quarto seja associado a **duas reservas diferentes** em datas sobrepostas.
  2. As datas (`data_checkin`, `data_checkout`) e o `estado_reserva` residem na tabela `reserva`, enquanto o `estado_manutencao` reside na tabela `quarto` — logo, a validação exige cruzar três tabelas (`reserva_quarto`, `quarto` e `reserva`).
* **Comportamento:**
  * Consulta a tabela `quarto` e bloqueia a operação (`RAISE EXCEPTION`) se o quarto estiver `'em_manutencao'` ou `'fora_de_servico'`.
  * Consulta a tabela `reserva` e verifica se já existe outra reserva ativa (`'pendente'` ou `'confirmada'`) para o mesmo `id_quarto` cujo intervalo de datas intersete a nova reserva (`existente.data_checkin < nova.data_checkout AND existente.data_checkout > nova.data_checkin`). Caso exista conflito, aborta a operação antes da escrita.

### Trigger 2: Controlo de Teto de Pagamentos e Confirmação Automática (`trg_gerirPagamento`)

* **Tabela e Evento:** `AFTER INSERT OR UPDATE` na tabela `pagamento`.
* **Por que razão um `CHECK` não basta:**
  1. Como uma reserva pode ser liquidada em várias prestações, validar se o valor acumulado pago ultrapassa o valor total da estadia exige agregar (`SUM`) múltiplas linhas da tabela `pagamento` e comparar com um valor calculado dinamicamente a partir das tabelas `reserva`, `reserva_quarto`, `quarto`, `tipo_quarto` e `reserva_servico`.
  2. Além da validação, a regra exige propagação automática de estado entre tabelas: assim que a soma das prestações pagas iguala o valor total da estadia, a reserva deve passar automaticamente de `'pendente'` para `'confirmada'`.
* **Comportamento:**
  * Impede o registo de pagamentos numa reserva `'cancelada'`.
  * Calcula o valor total da estadia dinamicamente a partir de `tipo_quarto.preco_noite * noites + reserva_servico`.
  * Soma todas as prestações com `estado_pagamento = 'pago'` da reserva e aborta (`RAISE EXCEPTION`) se o total exceder o valor total calculado da estadia.
  * Atualiza automaticamente `reserva.estado_reserva` para `'confirmada'` quando `total_pago` iguala o valor total da estadia e a reserva se encontra `'pendente'`.

---

## 3. Casos de Teste Realizados

Para validar o funcionamento dos triggers, foram executados os seguintes cenários de teste (tanto de bloqueio como de operação válida):

1. **Teste de *Overbooking* (Bloqueio esperado):** Tentativa de associar a uma nova reserva um quarto já ocupado num intervalo de datas sobreposto $\rightarrow$ **Rejeitado** pelo `trg_validarReserva` com `RAISE EXCEPTION`.
2. **Teste de Quarto em Manutenção (Bloqueio esperado):** Tentativa de associar um quarto com `estado_manutencao = 'em_manutencao'` a uma reserva ativa $\rightarrow$ **Rejeitado** com `RAISE EXCEPTION`.
3. **Teste *Back-to-Back* (Sucesso esperado):** Associação de um quarto com check-in no exato dia de check-out da reserva anterior $\rightarrow$ **Aceite** sem conflito (`r.data_checkout > v_checkin` é falso).
4. **Teste de Excesso de Pagamento (Bloqueio esperado):** Inserção de uma prestação cujo somatório ultrapassa `valor_total_estadia` $\rightarrow$ **Rejeitado** pelo `trg_gerirPagamento` com `RAISE EXCEPTION`.
5. **Teste de Confirmação Automática (Sucesso esperado):** Liquidação da última prestação em falta de uma reserva `'pendente'` $\rightarrow$ **Aceite** e estado da reserva atualizado automaticamente para `'confirmada'`.