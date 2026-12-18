workspace "Платформа зваженого рейтингування фільмів" "Модель C4, ЛР 8" {

    !impliedRelationships false

    model {
        user = person "Користувач" "Шукає фільми, оцінює їх і пише відгуки"
        critic = person "Кінокритик" "Верифікований користувач із підвищеною вагою голосу"
        admin = person "Адміністратор" "Верифікує критиків і модерує відгуки"

        omdb = softwareSystem "OMDb API" "Зовнішній каталог даних про фільми" "External"
        linkCheck = softwareSystem "Служба перевірки посилань" "Перевіряє дійсність і безпечність посилань" "External"

        platform = softwareSystem "Платформа рейтингування фільмів" "Зважений рейтинг фільмів, відгуки та модерація" {
            web = container "Веб-застосунок" "Інтерфейс пошуку, відгуків і модерації" "TypeScript, React (SPA)" "Browser"

            identity = container "Сервіс користувачів і верифікації" "Автентифікація, ролі, заявки критиків, демоут, журнал дій" "Go" {
                group "Шар представлення" {
                    authFilter = component "Фільтр автентифікації" "Перевіряє JWT і роль" "Go middleware"
                    authHandler = component "Обробник входу" "Реєстрація та вхід (UC-01)" "Go HTTP handler"
                    verifyHandler = component "Обробник заявок" "Подання й розгляд заявок (UC-07, UC-08)" "Go HTTP handler"
                    demoteHandler = component "Обробник демоуту" "Ініціювання та підтвердження (UC-09, UC-10)" "Go HTTP handler"
                    internalHandler = component "Внутрішній API" "Дані автора та запис дій для сервісу відгуків" "Go HTTP handler"
                }
                group "Шар застосунку й домену" {
                    authSvc = component "Керування входом" "Перевіряє пароль, видає JWT" "Go"
                    verifySvc = component "Керування верифікацією" "Сценарії заявки та присвоєння статусу критика" "Go"
                    demoteSvc = component "Керування демоутом" "Голосування адміністраторів і зниження ролі" "Go"
                }
                group "Шар інфраструктури" {
                    userRepo = component "Репозиторій користувачів" "Користувачі та профілі критиків" "Go, database/sql"
                    requestRepo = component "Репозиторій заявок" "Заявки на верифікацію та посилання" "Go, database/sql"
                    demoteRepo = component "Репозиторій демоуту" "Заявки на демоут і голоси" "Go, database/sql"
                    journalRepo = component "Репозиторій журналу" "Записи дій адміністраторів" "Go, database/sql"
                    txManager = component "Менеджер транзакцій" "Атомарність рішення" "Go, database/sql"
                    linkAdapter = component "Адаптер перевірки посилань" "Звертається до зовнішньої служби" "Go HTTP client"
                    reviewClient = component "Клієнт сервісу відгуків" "Скидає вагу голосу після демоуту" "Go HTTP client"
                }
            }

            catalog = container "Сервіс каталогу" "Пошук фільмів, кеш даних OMDb, списки переглянутого" "Go"
            review = container "Сервіс відгуків і рейтингу" "Відгуки, зважений рейтинг, модерація та заморозка" "Go"

            db = container "База даних movie_rating" "Окрема схема на кожен сервіс: users, catalog, reviews" "Amazon RDS for PostgreSQL" "Database"
            media = container "Сховище зображень" "Фото до відгуків, до 10 МБ" "Amazon S3" "Database"
        }

        user -> platform "Шукає фільми, залишає відгуки, подає заявку на статус критика"
        critic -> platform "Шукає фільми та публікує відгуки з підвищеною вагою"
        admin -> platform "Розглядає заявки, виконує демоут, модерує відгуки"
        platform -> omdb "Запитує дані про фільми"
        platform -> linkCheck "Надсилає посилання із заявок на перевірку"

        user -> web "Шукає фільми, пише відгуки, подає заявку" "HTTPS"
        critic -> web "Шукає фільми, публікує відгуки" "HTTPS"
        admin -> web "Розглядає заявки та модерує відгуки" "HTTPS"

        web -> identity "Вхід, заявки, демоут" "JSON/HTTPS"
        web -> catalog "Пошук фільмів, списки переглянутого" "JSON/HTTPS"
        web -> review "Відгуки, рейтинг, модерація" "JSON/HTTPS"

        catalog -> review "Запитує рейтинги фільмів" "JSON/HTTP"
        review -> catalog "Перевіряє, що фільм існує" "JSON/HTTP"
        review -> identity "Отримує дані для ваги голосу, записує дії в журнал" "JSON/HTTP"
        identity -> review "Скидає вагу голосу після демоуту" "JSON/HTTP"

        identity -> db "Читає й записує схему users" "SQL/TCP"
        catalog -> db "Читає й записує схему catalog" "SQL/TCP"
        review -> db "Читає й записує схему reviews" "SQL/TCP"
        review -> media "Зберігає та читає зображення" "S3 API/HTTPS"

        catalog -> omdb "Шукає фільми" "JSON/HTTPS"
        identity -> linkCheck "Перевіряє посилання із заявок" "JSON/HTTPS"

        web -> authFilter "Надсилає запити" "JSON/HTTPS"
        review -> internalHandler "Запитує дані автора, записує дії" "JSON/HTTP"
        authFilter -> authHandler "Передає запит входу"
        authFilter -> verifyHandler "Передає запит щодо заявки"
        authFilter -> demoteHandler "Передає запит демоуту"
        authHandler -> authSvc "Викликає"
        verifyHandler -> verifySvc "Викликає"
        demoteHandler -> demoteSvc "Викликає"
        internalHandler -> userRepo "Читає дані автора"
        internalHandler -> journalRepo "Додає запис"
        authSvc -> userRepo "Читає й зберігає користувача"
        verifySvc -> requestRepo "Читає та зберігає заявки"
        verifySvc -> userRepo "Змінює роль і профіль"
        verifySvc -> journalRepo "Додає запис"
        verifySvc -> txManager "Керує транзакцією"
        verifySvc -> linkAdapter "Перевіряє посилання"
        demoteSvc -> demoteRepo "Зберігає заявки та голоси"
        demoteSvc -> userRepo "Знижує роль"
        demoteSvc -> journalRepo "Додає запис"
        demoteSvc -> txManager "Керує транзакцією"
        demoteSvc -> reviewClient "Просить скинути вагу"
        userRepo -> db "Читає й записує" "SQL/TCP"
        requestRepo -> db "Читає й записує" "SQL/TCP"
        demoteRepo -> db "Читає й записує" "SQL/TCP"
        journalRepo -> db "Записує" "SQL/TCP"
        txManager -> db "Починає, фіксує, відкочує" "SQL/TCP"
        linkAdapter -> linkCheck "Надсилає посилання" "JSON/HTTPS"
        reviewClient -> review "Скидає вагу голосу" "JSON/HTTP"

        prod = deploymentEnvironment "Production" {
            deploymentNode "Пристрій користувача" "" "ПК або смартфон" {
                deploymentNode "Браузер" "" "Chrome, Safari, Firefox" {
                    webInst = containerInstance web
                }
            }
            deploymentNode "AWS" "" "Регіон eu-north-1" {
                alb = infrastructureNode "Балансувальник" "Приймає HTTPS-трафік" "AWS ALB"
                deploymentNode "Кластер" "" "Amazon EKS" {
                    ingress = infrastructureNode "Ingress" "Маршрутизує запити до сервісів" "Ingress Controller"
                    static = infrastructureNode "Роздача статики" "Віддає файли SPA" "nginx"
                    argo = infrastructureNode "Argo CD" "Розгортає поди сервісів" "GitOps"
                    prometheus = infrastructureNode "Prometheus" "Збирає метрики" "Prometheus"
                    grafana = infrastructureNode "Grafana" "Дашборди моніторингу" "Grafana"
                    deploymentNode "Consul Server" "" "Consul" "" 3 {
                        consul = infrastructureNode "Consul" "Реєстр і конфігурація сервісів" "Consul"
                    }
                    deploymentNode "Под користувачів" "" "Kubernetes Pod" "" 2 {
                        identityInst = containerInstance identity
                        sidecarIdentity = infrastructureNode "Sidecar користувачів" "Проксі service mesh" "Consul sidecar"
                    }
                    deploymentNode "Под каталогу" "" "Kubernetes Pod" "" 2 {
                        catalogInst = containerInstance catalog
                        sidecarCatalog = infrastructureNode "Sidecar каталогу" "Проксі service mesh" "Consul sidecar"
                    }
                    deploymentNode "Под відгуків" "" "Kubernetes Pod" "" 2 {
                        reviewInst = containerInstance review
                        sidecarReview = infrastructureNode "Sidecar відгуків" "Проксі service mesh" "Consul sidecar"
                    }
                }
                deploymentNode "Amazon RDS" "" "PostgreSQL 16, Multi-AZ" {
                    dbInst = containerInstance db
                }
                deploymentNode "Amazon S3" "" "Об'єктне сховище" {
                    mediaInst = containerInstance media
                }
            }

            webInst -> alb "Надсилає запити" "HTTPS"
            alb -> ingress "Передає трафік" "HTTP"
            ingress -> static "Запитує файли SPA" "HTTP"
            ingress -> identityInst "Передає запити" "HTTP"
            ingress -> catalogInst "Передає запити" "HTTP"
            ingress -> reviewInst "Передає запити" "HTTP"
            sidecarIdentity -> consul "Реєструє сервіс"
            sidecarCatalog -> consul "Реєструє сервіс"
            sidecarReview -> consul "Реєструє сервіс"
            argo -> identityInst "Розгортає"
            argo -> catalogInst "Розгортає"
            argo -> reviewInst "Розгортає"
            prometheus -> identityInst "Збирає метрики"
            prometheus -> catalogInst "Збирає метрики"
            prometheus -> reviewInst "Збирає метрики"
            grafana -> prometheus "Читає метрики"
        }
    }

    views {
        systemContext platform "Context" "Системний контекст платформи рейтингування фільмів" {
            include *
            autoLayout tb
        }

        container platform "Containers" "Контейнери платформи рейтингування фільмів" {
            include *
            autoLayout tb
        }

        component identity "Components" "Компоненти сервісу користувачів і верифікації" {
            include *
            autoLayout tb
        }

        dynamic platform "SearchMovie" "Динамічна діаграма UC-02 «Знайти фільм»: основний сценарій" {
            user -> web "Вводить назву фільму"
            web -> catalog "Запитує пошук за назвою"
            catalog -> omdb "Шукає фільми за назвою"
            catalog -> db "Оновлює кеш фільмів"
            catalog -> review "Запитує зважені рейтинги знайдених фільмів"
            review -> db "Читає відгуки, що враховуються"
            review -> catalog "Повертає рейтинги"
            catalog -> web "Повертає перелік фільмів із рейтингами"
            web -> user "Показує перелік фільмів"
            autoLayout lr
        }

        dynamic platform "SearchMovieOmdbDown" "Динамічна діаграма UC-02: гілка «OMDb API недоступний»" {
            user -> web "Вводить назву фільму"
            web -> catalog "Запитує пошук за назвою"
            catalog -> omdb "Шукає фільми за назвою"
            catalog -> web "Повідомляє, що каталог недоступний"
            web -> user "Показує повідомлення"
            autoLayout lr
        }

        deployment platform prod "Deployment" "Діаграма розгортання, середовище Production" {
            include *
            exclude relationship==webInst->identityInst
            exclude relationship==webInst->catalogInst
            exclude relationship==webInst->reviewInst
            autoLayout tb
        }

        styles {
            element "Person" {
                shape Person
                background #08427b
                color #ffffff
            }
            element "Software System" {
                background #438dd5
                color #ffffff
            }
            element "Container" {
                background #438dd5
                color #ffffff
            }
            element "Component" {
                background #b7d6f4
                color #000000
            }
            element "Infrastructure Node" {
                background #e5e5e5
                color #000000
            }
            element "Browser" {
                shape WebBrowser
            }
            element "Database" {
                shape Cylinder
            }
            element "External" {
                background #8b8b8b
                color #ffffff
            }
            relationship "Relationship" {
                style dashed
            }
        }
    }
}
