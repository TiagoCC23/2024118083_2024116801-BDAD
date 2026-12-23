# 7.5. Transações

## 1. Objetivo e Reprodutibilidade
Validar experimentalmente as propriedades transacionais do PostgreSQL — com foco na **atomicidade** (*tudo ou nada*) — através do script `sql/7.5.transactions.sql`, utilizando os blocos `BEGIN`, `COMMIT` e `ROLLBACK` em operações compostas do domínio hoteleiro.

### Como reproduzir
```powershell
chcp 65001
$env:PGCLIENTENCODING = "UTF8"
psql -U postgres -d hotel_db -v ON_ERROR_STOP=1 -f sql/6.4.seed.sql
psql -U postgres -d hotel_db -P pager=off -f sql/7.5.transactions.sql