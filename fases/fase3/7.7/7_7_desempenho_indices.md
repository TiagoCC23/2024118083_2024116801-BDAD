# 7.7. Desempenho e Índices

Esta secção documenta a experiência de avaliação de desempenho sobre a base de dados `hotel_db`, comparando o plano de execução e o tempo real de uma consulta de pesquisa por intervalo de datas na tabela `reserva` **antes** e **depois** da criação de um índice B-tree.

Os testes foram executados de forma reproduzível através do script `7.7.desempenho_indices.sql`.

---

## 1. Volume de dados e estado inicial

Utilizou-se o povoamento gerado pelo script `6.4.seed.sql`, que cria mais de 250 000 registos no total da base de dados, sendo a tabela `reserva` a mais volumosa.

* **Total de registos em `reserva`:** `68 448` linhas
* **Intervalo de datas (`data_checkin`):** `2023-02-05` a `2027-02-03` (~4 anos)
* **Índices existentes inicialmente em `reserva`:** apenas a chave primária:
  ```text
    indexname   |                                  indexdef
  --------------+-----------------------------------------------------------------------------
   reserva_pkey | CREATE UNIQUE INDEX reserva_pkey ON public.reserva USING btree (id_reserva)
  ```

---

## 2. Consulta analisada

A consulta simula uma operação frequente na receção de um hotel: listar as reservas com *check-in* previsto para uma semana específica (`2026-07-01` a `2026-07-07`):

```sql
SELECT id_reserva, id_cliente, estado_reserva, data_checkin, data_checkout
FROM reserva
WHERE data_checkin >= DATE '2026-07-01'
  AND data_checkin < DATE '2026-07-08';
```

Esta consulta devolve **319 reservas**, o que corresponde a apenas **0,47%** da tabela (**alta seletividade**).

---

## 3. Execução ANTES do índice

Sem índice em `data_checkin` (e após `ANALYZE reserva;` para atualizar as estatísticas):

### `EXPLAIN` (plano estimado)
```text
                                        QUERY PLAN
------------------------------------------------------------------------------------------
 Seq Scan on reserva  (cost=0.00..1652.72 rows=296 width=26)
   Filter: ((data_checkin >= '2026-07-01'::date) AND (data_checkin < '2026-07-08'::date))
(2 rows)
```

### `EXPLAIN ANALYZE` (execução real)
```text
                                                 QUERY PLAN
------------------------------------------------------------------------------------------------------------
 Seq Scan on reserva  (cost=0.00..1652.72 rows=296 width=26) (actual time=0.031..4.667 rows=319.00 loops=1)
   Filter: ((data_checkin >= '2026-07-01'::date) AND (data_checkin < '2026-07-08'::date))
   Rows Removed by Filter: 68129
   Buffers: shared hit=626
 Planning Time: 0.075 ms
 Execution Time: 4.696 ms
(6 rows)
```

---

## 4. Criação do índice

Criou-se um índice B-tree na coluna `data_checkin` e atualizaram-se as estatísticas da tabela:

```sql
CREATE INDEX idx_reserva_data_checkin ON reserva (data_checkin);
ANALYZE reserva;
```

---

## 5. Execução DEPOIS do índice

### `EXPLAIN` (plano estimado)
```text
                                             QUERY PLAN
----------------------------------------------------------------------------------------------------
 Bitmap Heap Scan on reserva  (cost=7.35..527.22 rows=298 width=26)
   Recheck Cond: ((data_checkin >= '2026-07-01'::date) AND (data_checkin < '2026-07-08'::date))
   ->  Bitmap Index Scan on idx_reserva_data_checkin  (cost=0.00..7.27 rows=298 width=0)
         Index Cond: ((data_checkin >= '2026-07-01'::date) AND (data_checkin < '2026-07-08'::date))
(4 rows)
```

### `EXPLAIN ANALYZE` (execução real)
```text
                                                               QUERY PLAN
----------------------------------------------------------------------------------------------------------------------------------------
 Bitmap Heap Scan on reserva  (cost=7.35..527.22 rows=298 width=26) (actual time=0.119..0.303 rows=319.00 loops=1)
   Recheck Cond: ((data_checkin >= '2026-07-01'::date) AND (data_checkin < '2026-07-08'::date))
   Heap Blocks: exact=264
   Buffers: shared hit=264 read=2
   ->  Bitmap Index Scan on idx_reserva_data_checkin  (cost=0.00..7.27 rows=298 width=0) (actual time=0.087..0.087 rows=319.00 loops=1)
         Index Cond: ((data_checkin >= '2026-07-01'::date) AND (data_checkin < '2026-07-08'::date))
         Index Searches: 1
         Buffers: shared read=2
 Planning Time: 0.084 ms
 Execution Time: 0.328 ms
(10 rows)
```

---

## 6. Comparação de resultados

| Métrica | Antes (sem índice) | Depois (com `idx_reserva_data_checkin`) | Diferença |
| :--- | :--- | :--- | :--- |
| **Plano de execução** | `Seq Scan` | `Bitmap Index Scan` + `Bitmap Heap Scan` | Evita leitura sequencial da tabela inteira |
| **Custo estimado (total)** | `1652.72` | `527.22` | **~3,1× menor** (-68,1%) |
| **Linhas lidas e descartadas** | `68 129` | `0` | Elimina filtragem inútil |
| **Páginas (`Buffers`)** | `626` (`hit`) | `266` (`264 hit` + `2 read`) | **~2,4× menos** (-57,5%) |
| **Tempo de planeamento** | `0.075 ms` | `0.084 ms` | Praticamente igual (+0,009 ms) |
| **Tempo de execução** | `4.696 ms` | `0.328 ms` | **~14,3× mais rápido** (-93,0%) |

---

## 7. Análise e conclusão

### Alterações no plano de execução
1. **Sem índice:** O PostgreSQL executou um `Seq Scan` (leitura sequencial), percorrendo todas as **626 páginas** da tabela `reserva` e aplicando o filtro linha a linha. Para devolver apenas **319** reservas, teve de ler e descartar **68 129** linhas (`Rows Removed by Filter`).
2. **Com índice:** O planeador substituiu o `Seq Scan` por dois passos:
   * **`Bitmap Index Scan`:** Percorreu a árvore B-tree do índice `idx_reserva_data_checkin` (`Index Searches: 1`, lendo apenas **2 páginas** do índice) para identificar rapidamente as localizações das 319 reservas da semana pedida.
   * **`Bitmap Heap Scan`:** Acedeu à tabela principal (*Heap*) apenas nas **264 páginas** exatas (`Heap Blocks: exact=264`) que continham essas reservas, ordenadas fisicamente para evitar leituras aleatórias.

Apesar de o custo *inicial* passar de `0.00` para `7.35` (devido ao tempo necessário para consultar o índice antes de devolver a primeira linha), o custo *total* desceu de `1652.72` para `527.22`, e o tempo real de execução baixou de **`4.696 ms`** para **`0.328 ms`**.

*Nota:* Foram lidas 264 páginas para 319 linhas porque o `6.4.seed.sql` gera as reservas por hotel e por quarto, distribuindo os *check-ins* da mesma semana por várias páginas distintas da tabela. Ainda assim, o índice evitou ler as restantes 360 páginas.

### Justificação do índice
* **Tipo de índice (B-tree):** É a estrutura adequada para pesquisas por igualdade e por intervalo (`>=` e `<`), mantendo os valores de `data_checkin` ordenados.
* **Características dos dados (seletividade):** Os dados cobrem cerca de 4 anos (`2023-02-05` a `2027-02-03`). Um filtro semanal seleciona menos de `0,5%` das linhas — cenário de elevada seletividade onde o uso de índice compensa amplamente face ao `Seq Scan`.
* **Frequência e escalabilidade:** Consultar *check-ins* por data ou intervalo semanal é uma operação diária num sistema hoteleiro. À medida que o histórico cresce ao longo dos anos, o `Seq Scan` degrada linearmente, enquanto o índice B-tree mantém tempos de resposta baixos.
* ***Trade-offs*:** Não foram criados índices adicionais desnecessários porque cada índice ocupa espaço em disco e acrescenta custo às operações de escrita (`INSERT`, `UPDATE`, `DELETE`).