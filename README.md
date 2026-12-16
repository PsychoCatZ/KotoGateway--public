# КотоШлюз

КотоШлюз — персональные входящие в Telegram. Отправь боту текст, ссылку или пересланный пост. Он сохранит оригинал, классифицирует запись через GPT‑6 Luna, создаст Markdown-карточку для Obsidian и ответит на исходное сообщение.

## Возможности MVP

- Приём текста и подписей пересланных постов из одного разрешённого личного чата. Ссылки сохраняются в карточке.
- Классификация в задачу, идею, материал для чтения или заметку. Неоднозначные записи помечаются «Нужно разобрать».
- Отдельная Markdown-карточка на запись с YAML-свойствами, оригинальным текстом, ссылками и резюме. У задач с явно указанным сроком и приоритетом есть соответствующие свойства.
- Ответ бота в Telegram. Если экспорт задержался, бот сообщает, что оригинал сохранён и карточка пока не готова.
- Общий Telegram-алерт на неожиданный сбой воркфлоу после настройки Error Workflow.

Голосовые заметки и извлечение текста веб-страниц запланированы следующим этапом.

## Как это работает

`Telegram → n8n Webhook → PostgreSQL → GPT-6 Luna → Markdown и реплай`

PostgreSQL хранит исходный JSON и служебное состояние. Webhook проверяет секрет и настройки владельца, затем подтверждает запрос после записи. Уникальная пара `(bot_id, update_id)` защищает от дубликатов. Очереди классификации, экспорта и ответа используют отдельные попытки, поэтому ошибка реплая или экспорта не отправляет сообщение в Luna повторно. Экспортёр атомарно заменяет файл по стабильному ID. При тайм-ауте после фактического принятия ответа Telegram возможен повтор реплая.

## Локальный запуск

Понадобятся Docker с Linux-контейнерами и Compose, PowerShell 7 для приведённых команд, тестовый Telegram-бот и доступ к модели `gpt-6-luna` через OpenAI Responses API.

```powershell
git clone https://github.com/PsychoCatZ/KotoGateway--public.git
cd KotoGateway--public
./Initialize-Local.ps1
docker compose config --quiet
docker compose up -d --wait
```

1. Открой [локальный редактор n8n](http://localhost:5678/) и создай учётную запись владельца. Редактор привязан к loopback. У PostgreSQL есть отдельные базы и роли для n8n и КотоШлюза.
2. Выполни `./Initialize-TelegramIntake.ps1`. Он применит миграцию 001, создаст Credentials для PostgreSQL и проверки заголовка вебхука, импортирует воркфлоу приёма и опубликует его локально. Скрипт рассчитан на Windows с Docker Desktop и контекстом `desktop-linux`.
3. Примени миграции очередей по порядку:

   ```powershell
   foreach ($migration in @('db/002-classification-queue.sql', 'db/003-delivery-queue.sql')) {
       Get-Content -Raw $migration | docker compose exec -T postgres sh -ec 'PGPASSWORD="$KOTOGATEWAY_DB_PASSWORD" exec psql -h 127.0.0.1 -U kotogateway -d kotogateway -v ON_ERROR_STOP=1'
       if ($LASTEXITCODE) { throw "Migration failed: $migration" }
   }
   ```

4. Импортируй в n8n оставшиеся четыре файла из `workflows/`. В узлах PostgreSQL выбери `KotoGateway PostgreSQL`, если привязка не подхватилась автоматически. Создай два Credentials в интерфейсе n8n:

   | Credential | Тип и поля | Узлы |
   |---|---|---|
   | KotoGateway Luna API | **Header Auth**, имя заголовка `Authorization`, значение `Bearer <ключ OpenAI>` | `Classify with Luna` |
   | KotoGateway Telegram API | **Telegram API**, токен бота в `Access Token` | `Send Telegram reply`, `Send alert` |

5. Добавь в `telegram_source` одну строку с числовыми ID тестового бота, своего личного чата и отправителя. Пока таблица пуста, входящие не записываются. Опубликуй воркфлоу с настроенными Credentials. Чтобы получать алерты, выбери **KotoGateway · Error alerts** в поле **Error Workflow** каждого рабочего воркфлоу.
6. Для реальных сообщений Telegram направь публичный HTTPS-прокси только на `POST /webhook/kotogateway/telegram`. Зарегистрируй URL через `setWebhook`, передав `allowed_updates: ["message"]` и значение `secret_token` из `local/telegram-webhook-secret`. Редактор оставь закрытым извне. Используй одного тестового бота для текущего окружения. [Telegram Bot API](https://core.telegram.org/bots/api#setwebhook)
7. Отправь боту тестовый текст. После реплая открой `local/export` как хранилище Obsidian. Карточка будет в `inbox/<id>.md`.

## Проверка и эксплуатация

Проверь, что Telegram-реплай относится к исходному сообщению, а в карточке сохранены оригинал и свойства. Для проверки дублей дважды подай один тестовый Update на webhook с правильным заголовком. В PostgreSQL должна остаться одна запись и один набор задач доставки. Статусы экспорта и ответа можно посмотреть в `telegram_delivery`. Если временный сбой исчерпал повторы, сохранившийся оригинал доступен в `telegram_inbox`.

Для остановки локальных контейнеров используй `docker compose down`. Для резервной копии нужны обе базы PostgreSQL. Храни `N8N_ENCRYPTION_KEY` отдельно от дампов, чтобы восстановленный n8n мог расшифровать Credentials. Сохраняй `.env` и `local/` вне Git. Обработка через Luna отправляет провайдеру содержимое входящей записи; вызовы используют `store: false`.

## Структура

| Путь | Назначение |
|---|---|
| `compose.yaml` | n8n, PostgreSQL и внутренний сервис экспорта |
| `db/` | Схема входящих, очередь классификации и задачи доставки |
| `workflows/` | Приём, Luna, экспорт Markdown, реплай и алерты |
| `docker/exporter/` | Запись Markdown по стабильному ID |
| `Initialize-*.ps1` | Подготовка локальных секретов и установка воркфлоу приёма |
