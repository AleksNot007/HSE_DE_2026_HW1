# ДЗ‑1. Первый ETL-пайплайн: REST API → PostgreSQL

Решение [ДЗ‑1 курса HSE Data Engineering 2026](https://github.com/boyar-vd/HSE_DE_2026/blob/main/hw/hw_1.md).
Ноутбук извлекает задачи из REST API, преобразует данные и загружает их в PostgreSQL.
Все стадии и проверки находятся в [`notebooks/etl.ipynb`](notebooks/etl.ipynb).

## 1. Источник данных

**JSONPlaceholder, REST API**, ресурс задач `todos`. Это открытый учебный набор
с синтетическими задачами, доступный по HTTPS без регистрации и API-ключа.
Он выбран потому, что позволяет воспроизводимо отработать пагинацию, обработку
сетевых ошибок и загрузку структурированного JSON без персональных данных.

- Документация: <https://jsonplaceholder.typicode.com/>.
- Endpoint: <https://jsonplaceholder.typicode.com/todos>.
- Первая страница: <https://jsonplaceholder.typicode.com/todos?_start=0&_limit=50>.
- Объём при проверке: **200 задач, 10 пользователей**, 4 страницы по 50 строк
  и завершающий запрос с пустым массивом. Всего 5 GET-запросов без учёта повторов.
- `_start` — смещение, `_limit` — размер страницы; чтение идёт до пустого ответа.
  Код не ограничивает выгрузку вручную первыми 200 строками.

### Схема источника

| Поле JSON | Тип | Значение |
|---|---|---|
| `userId` | integer | Положительный ID пользователя |
| `id` | integer | Положительный уникальный ID задачи |
| `title` | string | Название задачи |
| `completed` | boolean | Признак выполнения |

Реальный пример ответа для одной задачи:

```json
{"userId": 1, "id": 1, "title": "delectus aut autem", "completed": false}
```

При запросе страницы API возвращает массив таких объектов. Данные не сохраняются
локально: JSON обрабатывается в памяти; каталог `data/` исключён из Git.

## 2. Целевая таблица

PostgreSQL **15.15**, схема и таблица создаются [`init/init.sql`](init/init.sql)
при первом запуске с пустым volume.

| Поле `stg.todos` | Тип SQL | Ограничения / назначение |
|---|---|---|
| `todo_id` | INTEGER | PRIMARY KEY, > 0; исходный `id` |
| `user_id` | INTEGER | NOT NULL, > 0; исходный `userId` |
| `title` | TEXT | NOT NULL, непустой после удаления краевых пробелов |
| `completed` | BOOLEAN | NOT NULL |
| `title_length` | INTEGER | NOT NULL, равно `char_length(title)` |
| `loaded_at` | TIMESTAMPTZ | NOT NULL, время первой вставки, DEFAULT CURRENT_TIMESTAMP |

Transform проверяет обязательные поля, положительные целочисленные ID в диапазоне
PostgreSQL INTEGER, настоящий boolean, непустой текст и отсутствие NUL. Затем
переименовывает поля, нормализует пробелы, явно задаёт типы и вычисляет длину названия.
Дополнительные поля API игнорируются. Ошибка в любой строке останавливает всю пачку.

## 3. Архитектура

```mermaid
flowchart LR
    API["JSONPlaceholder REST API /todos"] -->|"HTTPS GET: _start / _limit"| E["Extract: пагинация и повторы"]
    E --> T["Transform: валидация, типы, очистка title"]
    T -->|"Одна транзакция, ON CONFLICT DO NOTHING"| DB[("PostgreSQL: stg.todos")]
    DB --> C["COUNT, первые 5, сверка пачки, повтор Load"]
```

API — внешний источник, отдельный контейнер для него не требуется. Целевая БД
работает в Docker, Jupyter — в локальном Python-окружении. Порт БД опубликован
только на `127.0.0.1`; данные хранятся в именованном volume `pg_data`.

## 4. Запуск с нуля

Нужны Git, **Python 3.14**, Docker Desktop / Docker Engine и Docker Compose v2
с поддержкой `--wait`. Также нужен доступ к PyPI, Docker Hub и JSONPlaceholder.
Команды выполняются из корня проекта.

### Клонирование и конфигурация

```bash
git clone https://github.com/AleksNot007/HSE_DE_2026_HW1.git
cd HSE_DE_2026_HW1
```

macOS / Linux:

```bash
cp .env.example .env
python3.14 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
```

Windows PowerShell (активация окружения не требуется):

```powershell
Copy-Item .env.example .env
py -3.14 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
```

`.env.example` содержит демонстрационные параметры для локального стенда.
При желании измените пароль в **`.env` до первого запуска**. Настоящие пароли
не записываются ни в ноутбук, ни в логи. Не добавляйте `.env` в Git.
Параметры API, размеры страниц, таймауты и число повторов тоже читаются из `.env`.

### Инфраструктура

```bash
docker compose config --quiet
docker compose up -d --wait
docker compose ps
docker compose exec postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT COUNT(*) FROM stg.todos;"'
```

На новом volume результат — `0`, контейнер — `healthy`. Образ имеет фиксированную
версию, а `healthcheck` проверяет готовность БД через `pg_isready`.

### Выполнение ноутбука

macOS / Linux, с активированным окружением:

```bash
python -m ipykernel install --sys-prefix --name python3 --display-name "Python 3 (HW1)"
jupyter lab notebooks/etl.ipynb
```

Windows PowerShell:

```powershell
.\.venv\Scripts\python.exe -m ipykernel install --sys-prefix --name python3 --display-name "Python 3 (HW1)"
.\.venv\Scripts\jupyter.exe lab notebooks/etl.ipynb
```

Выберите ядро **Python 3 (HW1)** и выполните **Kernel → Restart Kernel and Run All Cells**.
Править ячейки не требуется. Ноутбук сам находит `.env` из корня и `notebooks/`.
После успешного выполнения сохраните ноутбук, чтобы оставить фактический вывод.

Можно запустить без интерфейса (на Windows используйте путь к `jupyter.exe` выше):

```bash
jupyter nbconvert --to notebook --execute --inplace --ExecutePreprocessor.timeout=180 notebooks/etl.ipynb
```

### SQL-проверка

```bash
docker compose exec postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT COUNT(*) FROM stg.todos; SELECT * FROM stg.todos ORDER BY todo_id LIMIT 5;"'
```

Ожидается **200** строк на чистой БД. Для DBeaver: host `127.0.0.1`, port `15432`,
database `hw1`, user `etl_user`, пароль из `.env`. Если меняли настройки, используйте
свои значения. При занятом порте измените `POSTGRES_PORT` в `.env` и повторите `up`.

## 5. Фактический результат и идемпотентность

При проверке на чистой БД первый Load вставил **200** строк. Последняя ячейка
сверила все пять бизнес-полей каждой задачи с преобразованным источником и повторила
загрузку. Сохранённый вывод последней ячейки:

```text
COUNT(*) = 200
COUNT(DISTINCT todo_id) = 200
Совпадение с источником: 200/200 строк
Повторная загрузка: вставлено 0; строк до/после: 200/200
Проверка идемпотентности: OK (включая loaded_at)
Первые 5 строк (ORDER BY todo_id):
 todo_id  user_id                                                           title  completed  title_length
       1        1                                              delectus aut autem      False            18
       2        1                              quis ut nam facilis et officia qui      False            34
       3        1                                             fugiat veniam minus      False            19
       4        1                                                et porro tempora       True            16
       5        1 laboriosam mollitia et enim quasi adipisci quia provident illum      False            63
```

Повторите Run All: таблица останется на 200 строках, Load вставит 0.
Ключ `todo_id` и `ON CONFLICT DO NOTHING` сохраняют первую версию записи,
включая `loaded_at`. При изменении существующей задачи в API проверка обнаружит
расхождение: этот учебный пайплайн не обновляет уже загруженные ID.

![Скриншот фактического результата последней ячейки](docs/result.jpg)

## 6. Обработка ошибок и логирование

- GET-запросы имеют connect/read timeout и повторы для 429, 500, 502, 503, 504.
- Неуспешный HTTP, неверный JSON, пустой источник, повтор ID и превышение лимита
  страниц останавливают Extract до записи в БД.
- Transform проверяет схему и значения до Load.
- Подключение к PostgreSQL обёрнуто в `try/except`, сообщения подсказывают,
  какие настройки проверить. Ошибка SQL откатывает транзакцию целиком.
- Логи содержат стадии, смещения страниц, число извлечённых, вставленных
  и пропущенных строк. Пароль и DSN не выводятся.

Если БД недоступна: `docker compose ps` и `docker compose logs postgres`.
Если таблица не создана на старом volume, примените инициализацию явно:

```bash
docker compose exec -T postgres sh -c 'psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB"' < init/init.sql
```

Изменение пароля в `.env` не меняет пароль в существующей БД: верните прежнее
значение либо измените пароль средствами PostgreSQL.

Остановка с сохранением данных:

```bash
docker compose down
```

`docker compose down -v` удаляет данные этого учебного проекта. Для обычной
остановки `-v` не нужен. SQL инициализации автоматически выполняется только
при первом старте на пустом volume.

## 7. Структура и проверки

```text
.
├── README.md
├── .gitignore
├── .env.example
├── docker-compose.yml
├── requirements.txt
├── init/
│   └── init.sql
├── notebooks/
│   └── etl.ipynb
├── docs/
│   └── result.jpg
└── .github/workflows/
    └── etl.yml
```

Git исключает `.env`, `.venv/`, `data/`, `__pycache__/` и checkpoint-файлы.
Локально проверены два полных запуска ноутбука, ошибки типов и пагинации,
таймаут API, отказ подключения к БД и откат всей транзакции при нарушении CHECK.

GitHub Actions поднимает PostgreSQL через этот Compose, запускает ноутбук дважды
и проверяет число строк и уникальность ID. Выполненные ноутбуки сохраняются как
артефакты проверки. Секреты GitHub для этого учебного API не требуются.

## 8. Что можно улучшить

1. Хранить исходный JSON в S3/MinIO с датой получения и контрольной суммой.
2. Для изменяемых задач добавить `ON CONFLICT DO UPDATE`, `updated_at` и историю версий.
3. Перенести запуск по расписанию в Airflow, добавить метрики и уведомления об ошибках.
4. Для больших объёмов обрабатывать страницы потоково и загружать через COPY
   во временную таблицу с атомарным переносом в целевую.
5. Хранить секреты в менеджере секретов и выдать загрузчику отдельную роль с минимумом прав.
