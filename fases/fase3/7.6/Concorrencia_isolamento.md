# 7.6. Concorrência e Isolamento

Todas as experiências foram executadas sobre a base de dados `hotel_db` em duas sessões independentes do PostgreSQL abertas no **Query Tool** do pgAdmin (confirmadas através de `SELECT pg_backend_pid();`), executando um comando de cada vez pela ordem indicada.

---

## Experiência 1 — Leitura vs. atualização concorrente (`READ COMMITTED`)

- **Objetivo:** Verificar a ausência de *dirty read* (MVCC) e observar o fenómeno de *non-repeatable read* quando uma segunda sessão faz `COMMIT` durante uma transação em `READ COMMITTED`.
- **Estado inicial:**
  - Quarto `id_quarto = 1` consultado com `SELECT id_quarto, estado_manutencao FROM quarto WHERE id_quarto = 1;`
  - Valor inicial: `'livre_limpo'`.
- **Configuração:**
  - SGBD: PostgreSQL
  - Ferramenta: pgAdmin (2 separadores independentes do Query Tool)
  - Nível de isolamento: `READ COMMITTED` (por omissão)
  - PIDs das sessões: Sessão A = `30060` | Sessão B = `3840`
- **Comandos executados em cada sessão:**
  - **Sessão A:**
    ```sql
    BEGIN ISOLATION LEVEL READ COMMITTED;                     -- 1º
    SELECT estado_manutencao FROM quarto WHERE id_quarto = 1; -- 2º
    SELECT estado_manutencao FROM quarto WHERE id_quarto = 1; -- 5º
    SELECT estado_manutencao FROM quarto WHERE id_quarto = 1; -- 7º
    COMMIT;                                                   -- 8º
    ```
  - **Sessão B:**
    ```sql
    BEGIN;                                                                     -- 3º
    UPDATE quarto SET estado_manutencao = 'em_manutencao' WHERE id_quarto = 1; -- 4º
    COMMIT;                                                                    -- 6º
    ```
- **Ordem temporal das operações:**

| Passo | Sessão A | Sessão B | Resultado/observação |
| :--- | :--- | :--- | :--- |
| 1 | `BEGIN ISOLATION LEVEL READ COMMITTED;` | | Transação A iniciada |
| 2 | `SELECT estado_manutencao FROM quarto WHERE id_quarto = 1;` | | Devolve `'livre_limpo'` |
| 3 | | `BEGIN;` | Transação B iniciada |
| 4 | | `UPDATE quarto SET estado_manutencao = 'em_manutencao' WHERE id_quarto = 1;` | `UPDATE 1` (alteração ainda não confirmada) |
| 5 | `SELECT estado_manutencao FROM quarto WHERE id_quarto = 1;` | | Continua a devolver `'livre_limpo'` (sem *dirty read*) |
| 6 | | `COMMIT;` | Alteração gravada permanentemente |
| 7 | `SELECT estado_manutencao FROM quarto WHERE id_quarto = 1;` | | Passa a devolver `'em_manutencao'` (*non-repeatable read*) |
| 8 | `COMMIT;` | | Transação A terminada |

- **Resultado esperado:** A Sessão A não deve ver a alteração da Sessão B antes do `COMMIT` (passo 5), mas deve passar a vê-la após o `COMMIT` da Sessão B (passo 7).
- **Resultado observado:** A Sessão A não viu a alteração da Sessão B antes do `COMMIT` (passo 5) e passou a ver `'em_manutencao'` apenas após o `COMMIT` da Sessão B (passo 7).
- **Estado final:** `SELECT id_quarto, estado_manutencao FROM quarto WHERE id_quarto = 1;` → `'em_manutencao'`.
- **Análise e conclusão:** O PostgreSQL impediu leituras sujas (*dirty reads*) através de MVCC — a Sessão A nunca viu os dados não confirmados da Sessão B. Contudo, em `READ COMMITTED`, cada instrução SQL cria um novo *snapshot* dos dados confirmados, pelo que duas leituras iguais dentro da mesma transação devolveram valores diferentes (*non-repeatable read*) após o `COMMIT` da Sessão B. Num sistema hoteleiro, isto pode levar um rececionista a ler um quarto como livre no início de um processo e a encontrar um estado diferente segundos depois durante a mesma operação.

---

## Experiência 1b — Leitura vs. atualização concorrente (`REPEATABLE READ`)

- **Objetivo:** Demonstrar que, em `REPEATABLE READ`, o PostgreSQL mantém um *snapshot* consistente durante toda a transação, evitando *non-repeatable read* mesmo após o `COMMIT` de outra sessão.
- **Estado inicial:**
  - Quarto `id_quarto = 1` consultado com `SELECT id_quarto, estado_manutencao FROM quarto WHERE id_quarto = 1;`
  - Valor inicial: `'livre_limpo'` *(confirmado antes do passo 1)*.
- **Configuração:**
  - SGBD: PostgreSQL
  - Ferramenta: pgAdmin (2 separadores independentes do Query Tool)
  - Nível de isolamento: Sessão A em `REPEATABLE READ` | Sessão B em `READ COMMITTED` (por omissão)
  - PIDs das sessões: Sessão A = `30060` | Sessão B = `3840`
- **Comandos executados em cada sessão:**
  - **Sessão A:**
    ```sql
    BEGIN ISOLATION LEVEL REPEATABLE READ;                    -- 1º
    SELECT estado_manutencao FROM quarto WHERE id_quarto = 1; -- 2º
    SELECT estado_manutencao FROM quarto WHERE id_quarto = 1; -- 5º
    SELECT estado_manutencao FROM quarto WHERE id_quarto = 1; -- 7º
    COMMIT;                                                   -- 8º
    ```
  - **Sessão B:**
    ```sql
    BEGIN;                                                                     -- 3º
    UPDATE quarto SET estado_manutencao = 'em_manutencao' WHERE id_quarto = 1; -- 4º
    COMMIT;                                                                    -- 6º
    ```
- **Ordem temporal das operações:**

| Passo | Sessão A | Sessão B | Resultado/observação |
| :--- | :--- | :--- | :--- |
| 1 | `BEGIN ISOLATION LEVEL REPEATABLE READ;` | | Transação A iniciada |
| 2 | `SELECT estado_manutencao FROM quarto WHERE id_quarto = 1;` | | Devolve `'livre_limpo'` (fixa o *snapshot* de A) |
| 3 | | `BEGIN;` | Transação B iniciada |
| 4 | | `UPDATE quarto SET estado_manutencao = 'em_manutencao' WHERE id_quarto = 1;` | `UPDATE 1` (alteração ainda não confirmada) |
| 5 | `SELECT estado_manutencao FROM quarto WHERE id_quarto = 1;` | | Continua a devolver `'livre_limpo'` (sem *dirty read*) |
| 6 | | `COMMIT;` | Alteração gravada permanentemente na BD |
| 7 | `SELECT estado_manutencao FROM quarto WHERE id_quarto = 1;` | | Continua a devolver `'livre_limpo'` (*snapshot* isolado; sem *non-repeatable read*) |
| 8 | `COMMIT;` | | Transação A terminada |

- **Resultado esperado:** A Sessão A deve devolver `'livre_limpo'` nos passos 2, 5 e 7, mesmo depois do `COMMIT` da Sessão B. Só uma nova consulta executada após o `COMMIT` da Sessão A (passo 8) deve mostrar `'em_manutencao'`.
- **Resultado observado:** A Sessão A devolveu `'livre_limpo'` nos passos 2, 5 e 7, mesmo após o `COMMIT` da Sessão B. Apenas numa nova consulta executada depois do `COMMIT` da Sessão A (passo 8) passou a ser devolvido `'em_manutencao'`.
- **Estado final:** Nova consulta após o término de ambas as transações (`SELECT id_quarto, estado_manutencao FROM quarto WHERE id_quarto = 1;`) devolve `'em_manutencao'`.
- **Análise e conclusão:** Ao contrário de `READ COMMITTED`, o nível `REPEATABLE READ` no PostgreSQL cria o *snapshot* apenas na primeira consulta da transação e mantém-no inalterado até ao fim da mesma. A alteração da Sessão B tornou-se definitiva no passo 6, mas permaneceu invisível para a Sessão A até esta encerrar no passo 8. Em operações de relatório ou auditoria no sistema hoteleiro (ex.: fecho de faturação ou listagem de ocupação), este nível garante consistência interna entre múltiplas leituras.

---

## Experiência 2 — Atualização concorrente da mesma linha e bloqueios

- **Objetivo:** Demonstrar como o PostgreSQL gere atualizações concorrentes sobre o mesmo registo através de bloqueios ao nível da linha (*row-level locks*), garantindo que leituras não ficam bloqueadas e verificando o resultado final após ambos os `COMMIT`.
- **Estado inicial:**
  - Quarto `id_quarto = 1` reposto e consultado com `SELECT id_quarto, estado_manutencao FROM quarto WHERE id_quarto = 1;`
  - Valor inicial: `'livre_limpo'`.
- **Configuração:**
  - SGBD: PostgreSQL
  - Ferramenta: pgAdmin (2 separadores independentes do Query Tool)
  - Nível de isolamento: `READ COMMITTED` (por omissão em ambas as sessões)
  - PIDs das sessões: Sessão A = `30060` | Sessão B = `3840`
- **Comandos executados em cada sessão:**
  - **Sessão A:**
    ```sql
    BEGIN;                                                                     -- 1º
    UPDATE quarto SET estado_manutencao = 'em_manutencao' WHERE id_quarto = 1; -- 2º
    SELECT estado_manutencao FROM quarto WHERE id_quarto = 1;                  -- 3º
    COMMIT;                                                                    -- 7º
    SELECT estado_manutencao FROM quarto WHERE id_quarto = 1;                  -- 8º
    SELECT estado_manutencao FROM quarto WHERE id_quarto = 1;                  -- 11º
    ```
  - **Sessão B:**
    ```sql
    BEGIN;                                                                     -- 4º
    SELECT estado_manutencao FROM quarto WHERE id_quarto = 1;                  -- 5º
    UPDATE quarto SET estado_manutencao = 'em_limpeza' WHERE id_quarto = 1;    -- 6º
    SELECT estado_manutencao FROM quarto WHERE id_quarto = 1;                  -- 9º
    COMMIT;                                                                    -- 10º
    ```
- **Ordem temporal das operações:**

| Passo | Sessão A | Sessão B | Resultado/observação |
| :--- | :--- | :--- | :--- |
| 1 | `BEGIN;` | | Inicia transação A |
| 2 | `UPDATE quarto SET estado_manutencao = 'em_manutencao' WHERE id_quarto = 1;` | | `UPDATE 1` — adquire bloqueio exclusivo na linha |
| 3 | `SELECT estado_manutencao FROM quarto WHERE id_quarto = 1;` | | Devolve `'em_manutencao'` (A vê a sua alteração) |
| 4 | | `BEGIN;` | Inicia transação B |
| 5 | | `SELECT estado_manutencao FROM quarto WHERE id_quarto = 1;` | Devolve `'livre_limpo'` (leitura não bloqueia e não vê A) |
| 6 | | `UPDATE quarto SET estado_manutencao = 'em_limpeza' WHERE id_quarto = 1;` | **Bloqueada** à espera do término da Sessão A |
| 7 | `COMMIT;` | | Liberta o bloqueio; B desbloqueia imediatamente (`UPDATE 1`) |
| 8 | `SELECT estado_manutencao FROM quarto WHERE id_quarto = 1;` | | Devolve `'em_manutencao'` (estado gravado após A; B ainda não confirmou) |
| 9 | | `SELECT estado_manutencao FROM quarto WHERE id_quarto = 1;` | Devolve `'em_limpeza'` (B vê a sua própria alteração) |
| 10 | | `COMMIT;` | Grava `'em_limpeza'` permanentemente |
| 11 | `SELECT estado_manutencao FROM quarto WHERE id_quarto = 1;` | | Devolve `'em_limpeza'` (estado final após B) |

- **Resultado esperado:** A leitura da Sessão B (passo 5) deve decorrer sem bloqueio e devolver `'livre_limpo'`. O `UPDATE` da Sessão B (passo 6) deve ficar bloqueado até ao `COMMIT` da Sessão A (passo 7). Após o `COMMIT` da Sessão B (passo 10), uma nova leitura na Sessão A (passo 11) deve refletir `'em_limpeza'`.
- **Resultado observado:** A Sessão B ficou bloqueada ao tentar executar o `UPDATE` sobre o quarto `1` enquanto a Sessão A mantinha a transação aberta. Assim que a Sessão A executou `COMMIT`, a Sessão B desbloqueou e atualizou o estado para `'em_limpeza'`. Após o `COMMIT` da Sessão B, a leitura seguinte na Sessão A passou a devolver `'em_limpeza'`.
- **Estado final:** `SELECT id_quarto, estado_manutencao FROM quarto WHERE id_quarto = 1;` → `'em_limpeza'`.
- **Análise e conclusão:** O PostgreSQL utilizou bloqueio exclusivo ao nível da linha para impedir que duas transações alterassem o mesmo registo em simultâneo, mantendo as leituras livres de bloqueios via MVCC. Contudo, em `READ COMMITTED`, assim que a Sessão A terminou, a Sessão B retomou o `UPDATE` sobre a nova versão da linha e sobrescreveu `'em_manutencao'` com `'em_limpeza'` sem gerar erro (*lost update* lógico, caso ambas dependessem do estado anterior). No contexto do hotel, se um gestor marcar um quarto como `'em_manutencao'` e um rececionista/equipa de limpeza o alterar ao mesmo tempo para `'em_limpeza'`, o valor final depende apenas de quem confirmar por último — um problema mitigável com `REPEATABLE READ` (que aborta a segunda atualização concorrente) ou com `SELECT ... FOR UPDATE`.

---

## Experiência 3 — *Overbooking* concorrente (`READ COMMITTED` vs. `SERIALIZABLE`)

- **Objetivo:** Demonstrar que o trigger `trg_validarReserva` (RN03), por si só, não impede *overbooking* concorrente (*write skew*) no nível `READ COMMITTED`, e comprovar como o nível `SERIALIZABLE` deteta a dependência cruzada de leitura/escrita e garante a consistência.
- **Estado inicial:**
  - Quarto `id_quarto = 1` com `estado_manutencao = 'livre_limpo'`.
  - Consulta de verificação no intervalo `2027-12-01` a `2027-12-05`:
    ```sql
    SELECT r.id_reserva, r.id_cliente, r.estado_reserva, r.data_checkin, r.data_checkout, rq.id_quarto
    FROM reserva r
    JOIN reserva_quarto rq ON r.id_reserva = rq.id_reserva
    WHERE rq.id_quarto = 1
      AND r.data_checkin < DATE '2027-12-05'
      AND r.data_checkout > DATE '2027-12-01';
    ```
  - Resultado inicial: `0` linhas (quarto livre nesse intervalo).
- **Configuração:**
  - SGBD: PostgreSQL
  - Ferramenta: pgAdmin (2 separadores independentes do Query Tool)
  - Níveis de isolamento: **3a** em `READ COMMITTED` | **3b** em `SERIALIZABLE` (em ambas as sessões)
  - PIDs das sessões: Sessão A = `30060` | Sessão B = `3840`
- **Comandos executados em cada sessão:**
  - **Sessão A:**
    ```sql
    BEGIN ISOLATION LEVEL READ COMMITTED;                                 -- 1º (na 3b: SERIALIZABLE)
    INSERT INTO reserva (id_cliente, estado_reserva, num_hospedes, data_checkin, data_checkout)
    VALUES (1, 'confirmada', 1, '2027-12-01', '2027-12-05');              -- 2º
    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    VALUES (currval(pg_get_serial_sequence('reserva', 'id_reserva')), 1); -- 3º
    COMMIT;                                                               -- 7º
    ```
  - **Sessão B:**
    ```sql
    BEGIN ISOLATION LEVEL READ COMMITTED;                                 -- 4º (na 3b: SERIALIZABLE)
    INSERT INTO reserva (id_cliente, estado_reserva, num_hospedes, data_checkin, data_checkout)
    VALUES (2, 'confirmada', 1, '2027-12-01', '2027-12-05');              -- 5º
    INSERT INTO reserva_quarto (id_reserva, id_quarto)
    VALUES (currval(pg_get_serial_sequence('reserva', 'id_reserva')), 1); -- 6º
    COMMIT;                                                               -- 8º (na 3b, executar ROLLBACK; se a transação abortar)
    ```
- **Ordem temporal das operações:**

**Execução 3a (`READ COMMITTED`):**

| Passo | Sessão A | Sessão B | Resultado/observação |
| :--- | :--- | :--- | :--- |
| 1 | `BEGIN ISOLATION LEVEL READ COMMITTED;` | | Inicia transação A |
| 2 | `INSERT INTO reserva ...` (`id_cliente = 1`) | | `INSERT 0 1` |
| 3 | `INSERT INTO reserva_quarto ...` (`id_quarto = 1`) | | Trigger valida apenas linhas confirmadas; passa (`INSERT 0 1`) |
| 4 | | `BEGIN ISOLATION LEVEL READ COMMITTED;` | Inicia transação B |
| 5 | | `INSERT INTO reserva ...` (`id_cliente = 2`) | `INSERT 0 1` |
| 6 | | `INSERT INTO reserva_quarto ...` (`id_quarto = 1`) | Trigger não vê a inserção por confirmar de A; passa (`INSERT 0 1`) |
| 7 | `COMMIT;` | | Reserva de A gravada com sucesso |
| 8 | | `COMMIT;` | Reserva de B também gravada (**overbooking criado!**) |

**Execução 3b (`SERIALIZABLE`, após limpeza dos registos da 3a):**

| Passo | Sessão A | Sessão B | Resultado/observação |
| :--- | :--- | :--- | :--- |
| 1 | `BEGIN ISOLATION LEVEL SERIALIZABLE;` | | Inicia transação A |
| 2 | `INSERT INTO reserva ...` (`id_cliente = 1`) | | `INSERT 0 1` |
| 3 | `INSERT INTO reserva_quarto ...` (`id_quarto = 1`) | | `INSERT 0 1` (SSI regista leitura da disponibilidade do quarto 1) |
| 4 | | `BEGIN ISOLATION LEVEL SERIALIZABLE;` | Inicia transação B |
| 5 | | `INSERT INTO reserva ...` (`id_cliente = 2`) | `INSERT 0 1` |
| 6 | | `INSERT INTO reserva_quarto ...` (`id_quarto = 1`) | `INSERT 0 1` (SSI regista dependência cruzada A ↔ B) |
| 7 | `COMMIT;` | | Reserva de A gravada com sucesso |
| 8 | | `COMMIT;` | **Erro de serialização (`SQLSTATE 40001`)** — B é abortada |

- **Resultado esperado:**
  - **3a (`READ COMMITTED`):** Ambas as transações concluem `COMMIT` sem erro, violando a regra RN03 (duas reservas sobrepostas no mesmo quarto).
  - **3b (`SERIALIZABLE`):** A Sessão A conclui `COMMIT`, mas a Sessão B é abortada pelo PostgreSQL com erro de dependência de leitura/escrita (*could not serialize access due to read/write dependencies among transactions*), mantendo apenas uma reserva válida.
- **Resultado observado:**
  - **3a (`READ COMMITTED`):** Ambas as transações concluíram `COMMIT` sem erro, resultando em duas reservas sobrepostas para o quarto `1` (`id_reserva = 68456` e `id_reserva = 68457`).
  - **3b (`SERIALIZABLE`):** A Sessão A concluiu `COMMIT`, mas a tentativa de `COMMIT` da Sessão B foi abortada com o erro:
    ```text
    ERROR: could not serialize access due to read/write dependencies among transactions
    Reason code: Canceled on identification as a pivot, during commit attempt.
    ```
- **Estado final:**
  - Após **3a:** `2` reservas sobrepostas para o quarto `1` entre `2027-12-01` e `2027-12-05` *(eliminadas com `DELETE FROM reserva WHERE id_cliente IN (1, 2) AND data_checkin = DATE '2027-12-01' AND data_checkout = DATE '2027-12-05';` antes da 3b)*.
  - Após **3b:** `1` reserva válida para o quarto `1` *(eliminada no fim com o mesmo `DELETE` para manter o `hotel_db` limpo)*.
- **Análise e conclusão:** Nenhuma das duas transações viu dados não confirmados da outra em qualquer dos níveis (ausência de *dirty reads*). Em `READ COMMITTED`, como os dois `INSERT` incidem em linhas distintas (sem *lock* exclusivo em comum), o trigger `trg_validarReserva` não detetou a reserva paralela e ocorreu *write skew*. Em `SERIALIZABLE` (via *Serializable Snapshot Isolation*), o PostgreSQL não precisou de expor os dados não confirmados de A para B: em vez disso, monitorizou as dependências entre o que cada trigger leu (`IF EXISTS`) e o que cada sessão escreveu. Ao verificar que o resultado conjunto não equivale a nenhuma execução sequencial (`A → B` ou `B → A`), abortou a Sessão B. Num sistema hoteleiro real, isto exige que a aplicação trate erros `40001` repetindo a transação (ou, em alternativa complementar, use `SELECT ... FOR UPDATE` sobre a linha do `quarto` / uma restrição `EXCLUDE` ao nível do esquema) e que todas as sessões concorrentes utilizem o mesmo nível de isolamento.