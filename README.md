# Lab 11 - TCP Client/Server & Web API

Лабораторная работа №11 по дисциплине "Алгоритмические языки"

## 🚀 Быстрый старт

```bash
# Запустить все сервисы через Docker
cd Lab11
docker-compose up -d

# Или локально
chmod +x full-setup-lab11.sh
./full-setup-lab11.sh
```

## 📚 Документация

Полная документация: [Lab11/README.md](Lab11/README.md)

## 🔗 Сервисы

- **Web API**: http://localhost:5001/ (Swagger UI)
- **TCP Server**: localhost:5000
- **SQL Server**: localhost:1433

## 🏗️ Проекты

- `Lab11/TCPServer` - TCP сервер для цен акций
- `Lab11/TCPClient` - TCP клиент
- `Lab11/WebAPI` - REST API (Northwind Products)

## ✅ CI/CD

GitHub Actions автоматически собирает и тестирует все проекты.
См. `.github/workflows/lab11-ci.yml`
