# 7.5. Transações

## 1. Objetivo e Reprodutibilidade

Validar experimentalmente as propriedades transacionais do PostgreSQL — com foco na **atomicidade** (*tudo ou nada*) — através do script `sql/7.5.transactions.sql`, utilizando `BEGIN`, `COMMIT` e `ROLLBACK` em operações compostas do domínio hoteleiro.

### Como reproduzir

```powershell
chcp 65001
$env:PGCLIENTENCODING = "UTF8"

psql -U postgres -d postgres -v ON_ERROR_STOP=1 -f sql/6.3.schema.sql
psql -U postgres -d hotel_db -v ON_ERROR_STOP=1 -f sql/6.4.seed.sql
psql -U postgres -d hotel_db -v ON_ERROR_STOP=1 -f sql/7.3.triggers.sql
psql -U postgres -d hotel_db -P pager=off -f sql/7.5.transactions.sql
```

> **Nota:** O script `sql/7.5.transactions.sql` deve ser executado **sem** `-v ON_ERROR_STOP=1`, pois a Experiência 3 provoca intencionalmente um erro de regra de negócio para demonstrar a reversão transacional. Para evitar o impacto de desempenho dos triggers durante o povoamento em massa, `6.4.seed.sql` deve ser executado antes de `7.3.triggers.sql`.

---

## 2. Experiência 1 — Unidade lógica completa com `BEGIN ... COMMIT`

* **Objetivo:** Executar o registo completo de uma nova reserva (cabeçalho da reserva, alocação de quarto, registo de serviço adicional e liquidação integral) como uma única unidade lógica indivisível.
* **Estado inicial:**
  * `total_reservas = 68272`
  * `total_reserva_quarto = 71004`
  * `total_reserva_servico = 63728`
  * `total_pagamentos = 81579`
  * Sem reservas para o cliente `1` no período `2031-07-10` a `2031-07-12`.
* **Operações realizadas:**
  1. `BEGIN;`
  2. `INSERT INTO reserva` (cliente `1`, funcionário `NULL`, estado `'pendente'`, `1` hóspede, `2031-07-10` a `2031-07-12`);
  3. `INSERT INTO reserva_quarto` (alocação do quarto `1`);
  4. `INSERT INTO reserva_servico` (`2` unidades do serviço `1` ao preço unitário de catálogo);
  5. `INSERT INTO pagamento` (prestação `1` com valor calculado dinamicamente: 2 noites + total de serviços, estado `'pago'`, método `'mbway'`);
  6. `COMMIT;`.
* **Resultado esperado:** Todas as 4 inserções são aceites, o trigger `trg_gerirPagamento` atualiza automaticamente `reserva.estado_reserva` para `'confirmada'` e o `COMMIT` torna todas as alterações permanentes em conjunto.
* **Resultado observado:**
  * `BEGIN`, `INSERT 0 1` (×4), `COMMIT`.
  * Consulta final da reserva devolveu:
    `id_reserva = 68273 | estado_reserva = confirmada | data_checkin = 2031-07-10 | data_checkout = 2031-07-12 | valor_prestacao = 260.00 | estado_pagamento = pago`
* **Estado final:**
  * `total_reservas = 68273` (`+1`)
  * `total_reserva_quarto = 71005` (`+1`)
  * `total_reserva_servico = 63729` (`+1`)
  * `total_pagamentos = 81580` (`+1`)
* **Conclusão:** As quatro operações relacionadas (`reserva`, `reserva_quarto`, `reserva_servico` e `pagamento`) foram confirmadas em bloco e de forma coerente após o `COMMIT`, incluindo a promoção automática do estado da reserva pelo trigger `trg_gerirPagamento` (`230.00€` de alojamento + `30.00€` de serviços = `260.00€`).

---

## 3. Experiência 2 — Desistência a meio da operação com `ROLLBACK`

* **Objetivo:** Observar a reversão explícita de operações válidas já executadas dentro de uma transação quando o processo é cancelado antes da confirmação.
* **Estado inicial:**
  * `total_reservas = 68273`
  * `total_reserva_quarto = 71005`
  * Sem reservas para o cliente `1` em `2031-07-15`.
* **Operações realizadas:**
  1. `BEGIN;`
  2. `INSERT INTO reserva` (cliente `1`, estado `'pendente'`, `2031-07-15` a `2031-07-17`);
  3. `INSERT INTO reserva_quarto` (alocação do quarto `1`);
  4. `SELECT` de verificação **dentro** da própria transação;
  5. `ROLLBACK;`.
* **Resultado esperado:** Antes do `ROLLBACK`, a própria sessão vê a reserva inserida; após o `ROLLBACK`, ambas as inserções são anuladas e o estado final volta a ser idêntico ao estado inicial.
* **Resultado observado:**
  * `BEGIN`, `INSERT 0 1` (×2).
  * O `SELECT` dentro da transação devolveu 1 linha:
    `id_reserva = 68274 | estado_reserva = pendente | data_checkin = 2031-07-15 | data_checkout = 2031-07-17`
  * Após `ROLLBACK`, o `SELECT` para `2031-07-15` devolveu `(0 rows)`.
* **Estado final:**
  * `total_reservas = 68273` (inalterado)
  * `total_reserva_quarto = 71005` (inalterado)
* **Conclusão:** Mesmo sendo operações individualmente válidas, o `ROLLBACK` anulou integralmente a unidade de trabalho, evitando a persistência de uma reserva incompleta. *(Nota técnica: no PostgreSQL, o contador `IDENTITY` não recua em `ROLLBACK` — por isso o `id_reserva = 68274` fica "saltado" —, mas os dados das tabelas são 100% revertidos.)*

---

## 4. Experiência 3 — Situação de falha a meio da transação e atomicidade

* **Objetivo:** Comprovar a propriedade da **atomicidade** (*tudo ou nada*) quando ocorre uma falha numa operação posterior de uma transação com inserções prévias válidas.
* **Estado inicial:**
  * `total_reservas = 68273`
  * `total_reserva_quarto = 71005`
  * `total_pagamentos = 81580`
  * Sem reservas para o cliente `1` em `2031-07-20`.
* **Operações realizadas:**
  1. `BEGIN;`
  2. `INSERT INTO reserva` (cliente `1`, estado `'pendente'`, `2031-07-20` a `2031-07-22`) — válida;
  3. `INSERT INTO reserva_quarto` (alocação do quarto `1`) — válida;
  4. `INSERT INTO pagamento` com `valor_prestacao = 99999.99` e `estado_pagamento = 'pago'` — inválida (viola `trg_gerirPagamento`);
  5. Tentativa de `SELECT` ainda dentro da transação;
  6. `ROLLBACK;`.
* **Resultado esperado:** A inserção do pagamento falha com `RAISE EXCEPTION`, colocando a transação em estado abortado; qualquer comando seguinte antes do `ROLLBACK` é ignorado pelo PostgreSQL; após `ROLLBACK`, também as inserções válidas dos passos 2 e 3 são revertidas, não ficando nenhuma reserva órfã gravada.
* **Resultado observado:**
  * `BEGIN`, `INSERT 0 1` (reserva), `INSERT 0 1` (reserva_quarto).
  * No passo 4 ocorreu o erro esperado:
    ```text
    ERROR:  Pagamento inválido: total pago (99999.99€) excede o valor calculado da estadia (230.00€).
    CONTEXT:  PL/pgSQL function gerirpagamento_function() line 45 at RAISE
    ```
  * No passo 5 (ainda antes do `ROLLBACK`), o PostgreSQL recusou a consulta:
    ```text
    ERROR:  current transaction is aborted, commands ignored until end of transaction block
    ```
  * Após `ROLLBACK`, o `SELECT` para `2031-07-20` devolveu `(0 rows)`.
* **Estado final:**
  * `total_reservas = 68273` (inalterado)
  * `total_reserva_quarto = 71005` (inalterado)
  * `total_pagamentos = 81580` (inalterado)
* **Conclusão:** A experiência comprova a **atomicidade** das transações no PostgreSQL: ou todas as operações relacionadas terminam com sucesso, ou nenhuma produz efeito permanente. A falha no registo do pagamento impediu a continuação e a confirmação parcial da transação, revertendo também a reserva e a alocação de quarto inseridas anteriormente e preservando a integridade global da base de dados.

---

## 5. Resumo das Experiências

| Experiência | Mecanismo | Estado Inicial (`R / RQ / RS / P`) | Estado Final (`R / RQ / RS / P`) | Efeito nos Dados |
|---|---|---|---|---|
| **E1** | `BEGIN ... COMMIT` | `68272 / 71004 / 63728 / 81579` | `68273 / 71005 / 63729 / 81580` | Persistido em bloco (`confirmada`, `260.00€`) |
| **E2** | `BEGIN ... ROLLBACK` (voluntário) | `68273 / 71005 / 63729 / 81580` | `68273 / 71005 / 63729 / 81580` | Totalmente revertido (`0` linhas) |
| **E3** | `BEGIN ... ERROR ... ROLLBACK` (falha) | `68273 / 71005 / 63729 / 81580` | `68273 / 71005 / 63729 / 81580` | Totalmente revertido (`0` linhas órfãs) |

*(Legenda: `R` = `reserva`, `RQ` = `reserva_quarto`, `RS` = `reserva_servico`, `P` = `pagamento`.)*