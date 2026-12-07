return {
    en = {
        title = "Base Trimmer",
        description = "Removes decorative grass and flowers around your buildings. Client-side only. "
            .. "Grass of a switched-off group returns after re-entering the world.",
        options = {
            section_trim = {
                label = "Trim grass around",
            },
            TRIM_FOUNDATION = {
                label = "Foundations and stairs",
                description = "Including triangular foundations and the ladder.",
            },
            TRIM_WALLS = {
                label = "Walls, doors, pillars, roofs",
            },
            TRIM_FENCE = {
                label = "Fences",
            },
            TRIM_DEFENSE_WALL = {
                label = "Defensive walls and gates",
            },
            TRIM_PRODUCTION = {
                label = "Production",
                description = "Workbenches, assembly lines, furnaces, mines, logging, crushers, medicine.",
            },
            TRIM_FARM = {
                label = "Farms and kitchens",
                description = "Plantations, cooking pots, kitchens, feeding boxes.",
            },
            TRIM_PALS = {
                label = "Pals, beds, power, storage",
                description = "Palbox, ranch, breeding farm, incubators, beds, generators, hot springs, chests.",
            },
            TRIM_DEFENSE = {
                label = "Turrets and traps",
                description = "Also mines, sandbags and the alarm bell.",
            },
            TRIM_LIGHT = {
                label = "Lighting",
                description = "Torches, lamps, lanterns.",
            },
            TRIM_FURNITURE = {
                label = "Furniture and decorations",
                description = "Tables, chairs, flags, decorative trees, statues.",
            },
            TRIM_OTHER = {
                label = "Other",
                description = "Signs, fountain, flower bed, markets, headstone.",
            },
            section_exclude = {
                label = "Exceptions",
            },
            BUILDING_EXCLUDE_TEXT = {
                label = "Never trim around",
                description = "Parts of class names, comma-separated. To find them: \"Log building classes\".",
            },
            section_debug = {
                label = "Debug",
            },
            DEBUG = {
                label = "Write log",
                description = "Mod messages in ue4ss.log.",
            },
            LOG_BUILDING_CLASSES = {
                label = "Log building classes",
                description = "Once per class: name and group, for Exceptions. Needs \"Write log\".",
            },
        },
    },

    ru = {
        title = "Base Trimmer",
        description = "Убирает декоративную траву и цветы вокруг построек. Только на клиенте. "
            .. "Трава выключенной группы вернётся после перезахода в мир.",
        options = {
            section_trim = {
                label = "Обрезать траву вокруг",
            },
            TRIM_FOUNDATION = {
                label = "Фундаменты и лестницы",
                description = "В том числе треугольные фундаменты и приставная лестница.",
            },
            TRIM_WALLS = {
                label = "Стены, двери, колонны, крыши",
            },
            TRIM_FENCE = {
                label = "Ограды",
            },
            TRIM_DEFENSE_WALL = {
                label = "Защитные стены и ворота",
            },
            TRIM_PRODUCTION = {
                label = "Производство",
                description = "Верстаки, сборочные линии, печи, рудники, лесоповалы, дробилки, столы фармацевта.",
            },
            TRIM_FARM = {
                label = "Фермы и кухни",
                description = "Плантации, котелки, кухни, кормушки.",
            },
            TRIM_PALS = {
                label = "Палы, кровати, энергия, хранилища",
                description = "Палбокс, ферма для скота, инкубаторы, кровати, генераторы, источники, сундуки.",
            },
            TRIM_DEFENSE = {
                label = "Турели и ловушки",
                description = "А также мины, мешки с песком и сигнальный колокол.",
            },
            TRIM_LIGHT = {
                label = "Освещение",
                description = "Факелы, лампы, фонари.",
            },
            TRIM_FURNITURE = {
                label = "Мебель и декор",
                description = "Столы, стулья, флаги, декоративные деревья, статуи.",
            },
            TRIM_OTHER = {
                label = "Прочее",
                description = "Таблички, фонтан, клумба, рынки, надгробие.",
            },
            section_exclude = {
                label = "Исключения",
            },
            BUILDING_EXCLUDE_TEXT = {
                label = "Не обрезать траву вокруг",
                description = "Части имён классов через запятую. Узнать имена: «Писать классы построек в лог».",
            },
            section_debug = {
                label = "Отладка",
            },
            DEBUG = {
                label = "Писать лог",
                description = "Сообщения мода в ue4ss.log.",
            },
            LOG_BUILDING_CLASSES = {
                label = "Писать классы построек в лог",
                description = "Один раз на класс: имя и группа — для «Исключений». Нужен «Писать лог».",
            },
        },
    },
}
