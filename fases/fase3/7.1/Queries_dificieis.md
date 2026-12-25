# 7.1 — Queries Difíceis (`sql/7.1.dificult_queries.sql`)

Documentação das consultas SQL desenvolvidas sobre a base de dados **`hotel_db`** (PostgreSQL, codificação `UTF8`).

## Como executar

```bash
psql -U postgres -d hotel_db -f sql/7.1.dificult_queries.sql
```

> **Nota:** algumas queries usam valores de exemplo (datas, `id_cliente`, valor mínimo no `HAVING`) que podem ser ajustados consoante os dados carregados em `hotel_db`.

---

## Resumo das Queries

| Código | Descrição | Nível | Principais técnicas SQL |
| :--- | :--- | :--- | :--- |
| **Q01** | Quartos disponíveis num intervalo de datas | — | `JOIN`, `NOT EXISTS` |
| **Q02** | Histórico de reservas de um cliente | Simples | `JOIN`, `LEFT JOIN`, `WHERE`, `ORDER BY` |
| **Q03** | Faturação por método de pagamento num mês | Intermédia | `SUM`, `COUNT`, `GROUP BY`, `HAVING` |
| **Q04** | Número de reservas por serviço adicional | Simples | `LEFT JOIN`, `COUNT(DISTINCT ...)`, `GROUP BY` |
| **Q05** | Taxa de ocupação por tipo de quarto num período | — | CTEs (`WITH`), `LEAST`/`GREATEST`, `NULLIF`, `COALESCE` |
| **Q06** | Reservas pendentes de pagamento com check-in hoje | — | `JOIN`, `EXISTS`, `CURRENT_DATE` |
| **Q07** | Hotel com maior receita total no último mês | — | CTEs (`WITH`), `DISTINCT`, `LEAST`/`GREATEST`, `LIMIT 1` |
| **Q08** | Auditoria: reservas `'concluida'` com valor pago ≠ total | — | CTEs (`WITH`), `LEFT JOIN`, `ABS` |
| **Q09** | Taxa de cancelamento e receita perdida por hotel/mês | — | `DATE_TRUNC`, `COUNT(DISTINCT ...) FILTER`, `HAVING` |
| **Q10** | Clientes recorrentes com gasto acima da média | Avançada | CTEs (`WITH`), `GROUP BY`, `HAVING`, subconsulta |
| **Q11** | Ranking de serviços mais rentáveis por hotel | Avançada | CTEs (`WITH`), `LEFT JOIN`, Window Functions (`RANK`, `SUM OVER`) |

---

## Detalhe por Query

### Q01 — Quartos disponíveis num intervalo de datas
- **Objetivo:** listar quartos disponíveis entre duas datas (no exemplo, `2026-12-23` a `2026-12-28`).
- **Regras:** exclui quartos `'em_manutencao'` (aceita `'livre_limpo'` e `'em_limpeza'`), ignora reservas `'cancelada'` e permite reservas *back-to-back* (check-out no mesmo dia do novo check-in).
- **Lógica SQL:** usa `NOT EXISTS` com a condição de sobreposição `r.data_checkin < data_fim AND r.data_checkout > data_inicio`, evitando duplicação de quartos quando existem várias reservas.

### Q02 — Histórico de reservas de um cliente *(Simples)*
- **Objetivo:** mostrar o histórico de reservas de um cliente específico com hotel, quarto(s), datas e estado, ordenado da reserva mais recente para a mais antiga.
- **Regras:** filtra por cliente via `id_cliente` (no exemplo, `c.id_cliente = 1`), com alternativas comentadas para `c.nif` e `c.email`.
- **Lógica SQL:** usa `JOIN` com `cliente` e `LEFT JOIN` para `reserva_quarto`, `quarto` e `hotel` para não omitir reservas ainda sem quarto atribuído. Ordenado por `r.data_checkin DESC, r.id_reserva DESC, q.num_quarto`.

### Q03 — Faturação por método de pagamento num mês *(Intermédia)*
- **Objetivo:** calcular o número de pagamentos e o total faturado por método de pagamento num determinado mês (no exemplo, julho de `2026`).
- **Regras:** considera apenas `estado_pagamento = 'pago'` com `data_pagamento` dentro do intervalo `[2026-07-01, 2026-08-01)` (compatível com `DATE` e `TIMESTAMP`) e filtra métodos com faturação acima de um valor mínimo no `HAVING` (`> 100`, ajustável ou removível).
- **Lógica SQL:** `COUNT(*)`, `SUM(p.valor_prestacao)`, `GROUP BY p.metodo_pagamento` e `HAVING`.

### Q04 — Número de reservas por serviço adicional *(Simples)*
- **Objetivo:** contar em quantas reservas distintas cada serviço adicional foi utilizado.
- **Regras:** inclui serviços com `0` utilizações (ex.: `'Late Check-out'`).
- **Lógica SQL:** parte de `servico` com `LEFT JOIN` para `reserva_servico` e utiliza `COUNT(DISTINCT rs.id_reserva)` para evitar contagens repetidas da mesma reserva.

### Q05 — Taxa de ocupação por tipo de quarto num período
- **Objetivo:** apurar noites disponíveis, noites ocupadas e taxa de ocupação (%) por tipo de quarto num período (no exemplo, `2026-07-01` a `2026-08-01`).
- **Regras:** ignora reservas `'cancelada'` e quartos `'em_manutencao'`; recorta estadias que ultrapassam os limites do período.
- **Lógica SQL:** separa o cálculo nas CTEs `periodo`, `capacidade_por_tipo` e `noites_por_tipo`, usa `LEAST`/`GREATEST` para recortar noites, `COALESCE` para valores nulos e `NULLIF` para evitar divisão por zero.

### Q06 — Reservas pendentes de pagamento com check-in hoje
- **Objetivo:** listar reservas com check-in em `CURRENT_DATE` que ainda tenham pelo menos um pagamento pendente.
- **Regras:** considera `estado_reserva IN ('pendente', 'confirmada')` e `estado_pagamento = 'pendente'`.
- **Lógica SQL:** usa `EXISTS` em `pagamento` para não duplicar a reserva quando existem várias prestações pendentes.

### Q07 — Hotel com maior receita total no último mês
- **Objetivo:** identificar o hotel com maior receita total (alojamento + serviços) no período analisado (`2026-07-01` a `2026-08-01`).
- **Regras:** ignora reservas `'cancelada'` e agrega alojamento e serviços separadamente para não duplicar valores.
- **Lógica SQL:** na CTE `receita_servicos`, usa `SELECT DISTINCT rq.id_reserva, q.id_hotel` para garantir 1 linha por reserva/hotel antes de somar serviços. Termina com `ORDER BY receita_total DESC, h.nome_hotel LIMIT 1`.

### Q08 — Auditoria: reservas `'concluida'` com valor pago ≠ total
- **Objetivo:** detetar divergências entre o total efetivamente pago (`estado_pagamento = 'pago'`) e o total devido (`alojamento + serviços`) em reservas `'concluida'`.
- **Regras:** apresenta apenas as reservas em que `total_pago <> total_devido`.
- **Lógica SQL:** agrega separadamente em 3 CTEs (`alojamento_por_reserva`, `servico_aplicado`, `pago_por_reserva`), junta tudo com `LEFT JOIN` a partir de `reserva` + `cliente` e ordena por `ABS(diferenca) DESC`.

### Q09 — Taxa de cancelamento e receita perdida por hotel/mês
- **Objetivo:** calcular, por hotel e mês, o total de reservas, cancelamentos, taxa de cancelamento (%) e receita perdida estimada.
- **Regras:** apresenta apenas combinações hotel/mês acima de um limiar de cancelamento (`> 20%`).
- **Lógica SQL:** agrupa por mês com `DATE_TRUNC('month', r.data_checkin)::date`, utiliza `COUNT(DISTINCT r.id_reserva) FILTER (WHERE ...)` e `SUM(...) FILTER (WHERE ...)` e aplica o filtro final no `HAVING`.

### Q10 — Clientes recorrentes com gasto acima da média *(Avançada)*
- **Objetivo:** listar clientes com pelo menos 2 estadias concluídas cujo gasto total acumulado seja superior à média global por cliente (entre clientes com reservas `'concluida'`).
- **Regras:** apenas `estado_reserva = 'concluida'`, sem duplicar quartos ou serviços.
- **Lógica SQL:** utiliza 4 CTEs (`alojamento_por_reserva`, `servicos_por_reserva`, `gasto_por_reserva` e `gasto_por_cliente`) para calcular o valor exato por reserva e a média global. A query final aplica `GROUP BY` e `HAVING COUNT(gpr.id_reserva) >= 2 AND SUM(gpr.total_reserva) > (SELECT AVG(gasto_total) FROM gasto_por_cliente)`.

### Q11 — Ranking de serviços mais rentáveis por hotel *(Avançada)*
- **Objetivo:** gerar o ranking dos serviços mais rentáveis dentro de cada hotel e calcular o respetivo peso na receita de serviços e na receita total do hotel (alojamento + serviços).
- **Regras:** exclui reservas `'cancelada'`, evita duplicação de serviços em reservas com vários quartos e mantém serviços sem movimento (sem usar `CROSS JOIN`).
- **Lógica SQL:**
  - CTE `reserva_hotel` com `DISTINCT (id_reserva, id_hotel)` para não duplicar serviços (mesma técnica da Q07);
  - CTEs `receita_servico_hotel` e `alojamento_hotel` para separar as duas fontes de receita;
  - `FROM servico LEFT JOIN ...` garante que serviços sem utilização aparecem no resultado (com hotel `NULL` e receita `0`, colocados no final via `NULLS LAST`);
  - Window Functions: `RANK() OVER (PARTITION BY h.id_hotel ORDER BY ... DESC)` para o ranking e `SUM(...) OVER (PARTITION BY h.id_hotel)` para os percentuais de peso.

---

## Notas sobre o esquema assumido

Para as queries Q02, Q03, Q04 e Q11 foram assumidos os seguintes nomes de tabelas/colunas (confirmar com `\d <tabela>` no `psql` se necessário):

- `cliente.nif` (alternativa de filtro na Q02)
- `pagamento.metodo_pagamento` e `pagamento.data_pagamento` (Q03)
- `servico` com `id_servico` e `nome_servico` (Q04 e Q11)

## Verificação rápida de dados de teste

```sql
-- Listar clientes disponíveis para testar a Q02
SELECT id_cliente, nome, email FROM cliente;
```