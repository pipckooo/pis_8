workspace "Платформа рейтингування фільмів" "Модель C4 платформи зваженого рейтингування фільмів з верифікованою кінокритикою (ЛР № 8)" {

    !impliedRelationships false

    model {
        user = person "Звичайний користувач" "Шукає фільми, пише відгуки, подає заявку на статус кінокритика"
        critic = person "Кінокритик" "Пише відгуки з підвищеною вагою голосу"
        admin = person "Адміністратор" "Сам перевіряє соцмережі кандидатів, верифікує критиків, виконує демоут, модерує відгуки"

        omdb = softwareSystem "OMDb API" "Надає дані про фільми" "External"
        linkCheck = softwareSystem "Служба перевірки посилань" "Перевіряє, чи посилання із заявок валідні та не шкідливі" "External"

        platform = softwareSystem "Платформа рейтингування фільмів" "Зважений рейтинг фільмів з верифікованою кінокритикою" {

            web = container "Веб-застосунок" "Інтерфейс для всіх ролей" "JavaScript SPA" "Browser"

            userSvc = container "Мікросервіс користувачів" "Реєстрація, автентифікація, ролі, профілі критиків" "Go"
            movieSvc = container "Мікросервіс фільмів" "Пошук фільмів, кеш OMDb, список переглянутого" "Go"
            reviewSvc = container "Мікросервіс відгуків" "Відгуки, зображення, зважений рейтинг, заморозка" "Go"

            modSvc = container "Мікросервіс модерації" "Верифікація, демоут, рішення щодо відгуків, журнал дій" "Go" {
                group "Шар представлення" {
                    authFilter = component "Фільтр автентифікації" "Перевіряє JWT і роль адміністратора (QR-03)" "Go middleware"
                    verCtl = component "Контролер верифікації" "Приймає запити щодо заявок (UC-08)" "Go HTTP handler"
                    demCtl = component "Контролер демоуту" "Ініціювання та підтвердження (UC-09, UC-10)" "Go HTTP handler"
                    spamCtl = component "Контролер модерації відгуків" "Рішення щодо заморожених відгуків (UC-13)" "Go HTTP handler"
                }
                group "Шар застосунку й домену" {
                    verMgr = component "Керування верифікацією" "Розгляд заявки та узгодженість рішення (UC-08)" "Go-пакет"
                    demMgr = component "Керування демоутом" "Правило: ініціатор і два погодження (FR-08)" "Go-пакет"
                    spamMgr = component "Керування модерацією відгуків" "Відновлення або видалення відгуку" "Go-пакет"
                }
                group "Шар інфраструктури" {
                    repos = component "Репозиторії MySQL" "Заявки, демоут, журнал, транзакція (Repository)" "Go, database/sql"
                    userClient = component "Клієнт мікросервісу користувачів" "Читає та змінює роль користувача (Adapter)" "Go, HTTP"
                    reviewClient = component "Клієнт мікросервісу відгуків" "Читає та змінює статус відгуку (Adapter)" "Go, HTTP"
                    linkAdapter = component "Адаптер перевірки посилань" "Запитує перевірку валідності та безпечності посилань (Adapter)" "Go, HTTP"
                }
            }

            userDb = container "БД користувачів" "users, critic_profiles" "Amazon RDS, MySQL 8" "Database"
            movieDb = container "БД фільмів" "movies, watched_movies" "Amazon RDS, MySQL 8" "Database"
            reviewDb = container "БД відгуків" "reviews (з vote_weight), review_images, movie_freezes" "Amazon RDS, MySQL 8" "Database"
            modDb = container "БД модерації" "verification_requests, request_links, demotion_requests, demotion_approvals, admin_actions (з request_id, demotion_id)" "Amazon RDS, MySQL 8" "Database"
            media = container "Сховище зображень" "Фото до відгуків, до 10 МБ" "Amazon S3" "Database"
        }

        // Рівень 1 - контекст
        user -> platform "Шукає фільми, пише відгуки, подає заявку"
        critic -> platform "Шукає фільми та публікує рецензії"
        admin -> platform "Розглядає заявки та модерує відгуки"
        platform -> omdb "Запитує дані про фільми"
        platform -> linkCheck "Перевіряє валідність і безпечність посилань"

        // Рівень 2 - контейнери
        user -> web "Шукає фільми, пише відгуки, подає заявку" "HTTPS"
        critic -> web "Шукає фільми та публікує рецензії" "HTTPS"
        admin -> web "Розглядає заявки та вводить рішення" "HTTPS"

        web -> userSvc "Входить і читає профілі" "JSON/HTTPS"
        web -> movieSvc "Шукає фільми" "JSON/HTTPS"
        web -> reviewSvc "Надсилає відгуки та заморожує прийом" "JSON/HTTPS"
        web -> modSvc "Надсилає заявки та рішення" "JSON/HTTPS"

        movieSvc -> omdb "Шукає фільми за назвою" "JSON/HTTPS"
        movieSvc -> reviewSvc "Запитує зважений рейтинг" "JSON/HTTP, Consul"
        reviewSvc -> userSvc "Запитує дані для ваги голосу" "JSON/HTTP, Consul"
        modSvc -> userSvc "Читає та змінює роль користувача" "JSON/HTTP, Consul"
        modSvc -> reviewSvc "Читає та змінює статус відгуків" "JSON/HTTP, Consul"
        modSvc -> linkCheck "Перевіряє, чи посилання валідні та безпечні" "JSON/HTTPS"

        userSvc -> userDb "Читає й записує дані" "SQL/TCP"
        movieSvc -> movieDb "Читає й записує дані" "SQL/TCP"
        reviewSvc -> reviewDb "Читає й записує дані" "SQL/TCP"
        modSvc -> modDb "Читає й записує дані" "SQL/TCP"
        reviewSvc -> media "Зберігає та читає зображення" "S3 API/HTTPS"

        // Рівень 3 - компоненти мікросервісу модерації
        web -> authFilter "Надсилає запити з JWT" "JSON/HTTPS"
        authFilter -> verCtl "Передає запит щодо заявки"
        authFilter -> demCtl "Передає запит щодо демоуту"
        authFilter -> spamCtl "Передає рішення щодо відгуку"
        verCtl -> verMgr "Запускає розгляд заявки"
        demCtl -> demMgr "Запускає демоут"
        spamCtl -> spamMgr "Запускає обробку відгуку"
        verMgr -> repos "Зберігає заявку й запис журналу"
        verMgr -> userClient "Надає статус кінокритика"
        verMgr -> linkAdapter "Перевіряє валідність і безпечність посилань"
        demMgr -> repos "Зберігає голоси й запис журналу"
        demMgr -> userClient "Знижує роль"
        demMgr -> reviewClient "Скидає вагу голосу у відгуках"
        spamMgr -> repos "Додає запис журналу"
        spamMgr -> reviewClient "Відновлює або видаляє відгук"
        repos -> modDb "Читає й записує дані" "SQL/TCP"
        userClient -> userSvc "Читає та змінює роль" "JSON/HTTP, Consul"
        reviewClient -> reviewSvc "Змінює статус і вагу відгуків" "JSON/HTTP, Consul"
        linkAdapter -> linkCheck "Перевіряє валідність і безпечність посилань" "JSON/HTTPS"

        production = deploymentEnvironment "Production" {
            deploymentNode "Пристрій користувача" "" "ПК або смартфон, веб-браузер" {
                webInst = containerInstance web
            }
            deploymentNode "Зберігання конфігурації" "" "Git-хостинг" {
                gitRepo = infrastructureNode "Git-репозиторій" "Helm-чарти та конфігурація сервісів" "Git"
            }
            deploymentNode "AWS" "" "Регіон eu-north-1" {
                nlb = infrastructureNode "Балансувальник" "Приймає HTTPS-з'єднання, розшифровує TLS і передає трафік в Ingress" "AWS NLB"
                deploymentNode "Кластер EKS" "Розгортання Helm-чартами через Argo CD" "Amazon EKS" {
                    ingress = infrastructureNode "Ingress" "Маршрутизує HTTP-запити за шляхом до сервісів" "Kubernetes Ingress"
                    staticWeb = infrastructureNode "Сервер статичних файлів" "Віддає файли SPA" "nginx"
                    argocd = infrastructureNode "Argo CD" "Синхронізує Deployment і Service зі станом у Git; поди створює Kubernetes" "Argo CD"
                    deploymentNode "Consul-сервери" "Кворум із трьох реплік (QR-02)" "Kubernetes StatefulSet" {
                        instances 3
                        consul = infrastructureNode "Consul-сервер" "Реєстр сервісів і конфігурація мережі" "HashiCorp Consul"
                    }
                    deploymentNode "Service користувачів" "За ним два поди з репліками (QR-02)" "Kubernetes Service, подів: 2" {
                        userInst = containerInstance userSvc
                        userProxy = infrastructureNode "Consul sidecar" "Проксі зв'язку між сервісами" "Consul Connect, Envoy"
                    }
                    deploymentNode "Service фільмів" "За ним два поди з репліками (QR-02)" "Kubernetes Service, подів: 2" {
                        movieInst = containerInstance movieSvc
                        movieProxy = infrastructureNode "Consul sidecar" "Проксі зв'язку між сервісами" "Consul Connect, Envoy"
                    }
                    deploymentNode "Service відгуків" "За ним два поди з репліками (QR-02)" "Kubernetes Service, подів: 2" {
                        reviewInst = containerInstance reviewSvc
                        reviewProxy = infrastructureNode "Consul sidecar" "Проксі зв'язку між сервісами" "Consul Connect, Envoy"
                    }
                    deploymentNode "Service модерації" "За ним два поди з репліками (QR-02)" "Kubernetes Service, подів: 2" {
                        modInst = containerInstance modSvc
                        modProxy = infrastructureNode "Consul sidecar" "Проксі зв'язку між сервісами" "Consul Connect, Envoy"
                    }
                    deploymentNode "Моніторинг" "Метрики та дашборди" "Kubernetes namespace" {
                        prometheus = infrastructureNode "Prometheus" "Збирає та зберігає метрики сервісів" "Prometheus"
                        grafana = infrastructureNode "Grafana" "Дашборди доступності та часу відповіді" "Grafana"
                    }
                }
                deploymentNode "Сервер баз даних" "Окрема схема для кожного сервісу" "Amazon RDS for MySQL, Multi-AZ" {
                    userDbInst = containerInstance userDb
                    movieDbInst = containerInstance movieDb
                    reviewDbInst = containerInstance reviewDb
                    modDbInst = containerInstance modDb
                }
                deploymentNode "Об'єктне сховище" "" "Amazon S3" {
                    mediaInst = containerInstance media
                }
            }
            webInst -> nlb "Надсилає запити" "HTTPS, порт 443"
            nlb -> ingress "Передає розшифрований трафік" "HTTP/TCP"
            ingress -> staticWeb "Запитує файли SPA" "HTTP"
            ingress -> userInst "Передає запити" "HTTP"
            ingress -> movieInst "Передає запити" "HTTP"
            ingress -> reviewInst "Передає запити" "HTTP"
            ingress -> modInst "Передає запити" "HTTP"
            userProxy -> consul "Реєструє сервіс і отримує адреси" "gRPC"
            movieProxy -> consul "Реєструє сервіс і отримує адреси" "gRPC"
            reviewProxy -> consul "Реєструє сервіс і отримує адреси" "gRPC"
            modProxy -> consul "Реєструє сервіс і отримує адреси" "gRPC"
            prometheus -> userInst "Збирає метрики" "HTTP /metrics"
            prometheus -> movieInst "Збирає метрики" "HTTP /metrics"
            prometheus -> reviewInst "Збирає метрики" "HTTP /metrics"
            prometheus -> modInst "Збирає метрики" "HTTP /metrics"
            grafana -> prometheus "Запитує метрики" "PromQL/HTTP"
            argocd -> gitRepo "Читає Helm-чарти та стежить за змінами" "Git/HTTPS"
            argocd -> userInst "Розгортає та оновлює" "Kubernetes API"
            argocd -> movieInst "Розгортає та оновлює" "Kubernetes API"
            argocd -> reviewInst "Розгортає та оновлює" "Kubernetes API"
            argocd -> modInst "Розгортає та оновлює" "Kubernetes API"
        }
    }

    views {
        systemContext platform "Context" "Діаграма системного контексту" {
            include *
            autoLayout tb
        }

        container platform "Containers" "Діаграма контейнерів" {
            include *
            autoLayout tb
        }

        component modSvc "Components" "Діаграма компонентів мікросервісу модерації" {
            include *
            autoLayout tb
        }

        dynamic platform "UC08" "UC-08 Розглянути заявку на верифікацію (гілка схвалення)" {
            admin -> web "Відкриває перелік і обирає заявку"
            web -> modSvc "Запитує заявку"
            modSvc -> modDb "Читає заявку та посилання"
            modSvc -> linkCheck "Перевіряє, чи посилання валідні та безпечні"
            admin -> web "Сам перевіряє соцмережі та схвалює заявку"
            web -> modSvc "Надсилає рішення"
            modSvc -> modDb "Блокує заявку та перевіряє її статус"
            modSvc -> userSvc "Надає статус кінокритика"
            userSvc -> userDb "Змінює роль і створює профіль"
            modSvc -> modDb "Зберігає статус заявки та запис журналу"
            autoLayout lr
        }

        deployment platform production "Deployment" "Діаграма розгортання, Production" {
            include *
            exclude relationship==webInst->userInst
            exclude relationship==webInst->movieInst
            exclude relationship==webInst->reviewInst
            exclude relationship==webInst->modInst
            autoLayout lr
        }

        styles {
            element "Element" {
                color #ffffff
            }
            element "Person" {
                shape Person
                background #08427b
            }
            element "Software System" {
                background #438dd5
            }
            element "External" {
                background #8b8b8b
            }
            element "Container" {
                background #438dd5
            }
            element "Browser" {
                shape WebBrowser
            }
            element "Database" {
                shape Cylinder
            }
            element "Component" {
                background #b7d6f4
                color #000000
            }
            element "Infrastructure Node" {
                background #e5e5e5
                color #000000
            }
            relationship "Relationship" {
                style dashed
            }
        }
    }
}
