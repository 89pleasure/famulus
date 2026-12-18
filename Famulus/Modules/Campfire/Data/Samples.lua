-- Data of the fellows: the samples' zones, the bosses of two of
-- them and the people per language (/fam fellows demo, the settings'
-- pictures). Read by FellowService at run time. Mira, Borin and Lysa are the
-- friends of the chronicle's samples (Modules/Chronicle/Data/Samples.lua).

local _, ns = ...
local FellowService = ns.FellowService

-- Temporary aliases and stock for the isolated demo session.
FellowService.DEMO_ALIASES = {
    ["Kaelric Stormblade"] = "Kai", ["Thessa Moonfall"] = "Tess",
    ["Balduk Stoneheart"] = "Ben", ["Grimtusk Ironhide"] = "Max",
}
FellowService.DEMO_STOCK = {
    [4306] = { bags = 8, bank = 12, total = 20 },
    [3575] = { bags = 6, bank = 0, total = 6 },
    [2450] = { bags = 3, bank = 9, total = 12 },
    [2319] = { bags = 0, bank = 7, total = 7 },
    -- Plans at 55, 100 and 170. Neither smith meets the last minimum.
    [2881] = { skill = 164, bags = 1, bank = 0, total = 1 },
    [2882] = { skill = 164, bags = 1, bank = 0, total = 1 },
    [3873] = { skill = 164, bags = 1, bank = 0, total = 1 },
    -- Patterns at 50, 150 and 175. Only the board sees the last one.
    [2408] = { skill = 165, bags = 1, bank = 0, total = 1 },
    [4299] = { skill = 165, bags = 1, bank = 0, total = 1 },
    [4301] = { skill = 165, bags = 0, bank = 1, total = 1 },
    -- Borin wants this pattern and Lysa offers it for our tailoring request.
    [2598] = { skill = 197, bags = 1, bank = 0, total = 1 },
}

-- Wanted and offered item IDs, in SamplePerson order. Overlapping lists
-- exercise both match filters and the grouped item view.
FellowService.DEMO_EXCHANGE = {
    professions = {
        "164:145,186:173", "197:182,333:120", "165:50,182:141",
        "165:185,393:209", "186:132,202:120", "164:55,171:75",
    },
    own = { { 2592, 4306 }, { 3575, 2450 }, recipes = { 197 } },
    posts = {
        { { 2592, 4306, 4338 }, { 1529 }, recipes = { 164 } },
        { { 3575, 3860, 4306 }, { 2592, 2589 }, recipes = { 197 } },
        { { 2450 }, { 4306, 2592, 3356, 2598 }, recipes = { 165 } },
        { { 2319, 4234, 4306 }, {}, recipes = { 165 } },
        { {}, { 3575, 2840, 2841, 3860 } },
        { { 2450, 3356, 1529, 4306 }, { 2592 }, recipes = { 164 } },
    },
    offline = { [4] = true, [6] = true },
}

-- Person 4 remains the interested player. The first dungeon follows the
-- player's quest log; the other two illustrate different loading screens.
FellowService.DEMO_PLANS = {
    { person = 1, kinds = { "dungeon" }, roles = "d" },
    { person = 2, kinds = { "quest", "level" } },
    { person = 3, kinds = { "pvp" } },
    { person = 5, kinds = { "dungeon" }, roles = "td", dungeon = 70 }, -- Uldaman
    { person = 6, kinds = { "dungeon" }, roles = "hd", dungeon = 36 }, -- The Deadmines
}

-- Fictional titles for the readiness cards when the character has no
-- matching quests. These never enter the quest index or a message.
FellowService.DEMO_QUESTS = {
    zone = 1431, -- Duskwood
    dungeon = 34, -- The Stockade
    levels = { quest = { 24, 25, 27, 29 }, dungeon = { 25, 26, 27, 29 } },
    enUS = {
        quest = { "Lanterns in the Mist", "The Missing Courier", "Tracks by the Mill", "The Last Night Watch" },
        dungeon = { "The Jailer’s Keys", "A Letter from Cell Seven", "Quell the Riot", "The Secret Passage" },
    },
    deDE = {
        quest = { "Laternen im Nebel", "Der vermisste Bote", "Spuren an der Mühle", "Die letzte Nachtwache" },
        dungeon = { "Die Schlüssel des Kerkermeisters", "Ein Brief aus Zelle sieben", "Schlagt den Aufstand nieder", "Der Geheimgang" },
    },
    esES = {
        quest = { "Faroles en la niebla", "El mensajero desaparecido", "Huellas junto al molino", "La última guardia nocturna" },
        dungeon = { "Las llaves del carcelero", "Una carta de la celda siete", "Sofoca el motín", "El pasadizo secreto" },
    },
    frFR = {
        quest = { "Des lanternes dans la brume", "Le messager disparu", "Des traces près du moulin", "La dernière garde de nuit" },
        dungeon = { "Les clés du geôlier", "Une lettre de la cellule sept", "Matez la révolte", "Le passage secret" },
    },
    itIT = {
        quest = { "Lanterne nella nebbia", "Il messaggero scomparso", "Tracce al mulino", "L’ultima guardia notturna" },
        dungeon = { "Le chiavi del carceriere", "Una lettera dalla cella sette", "Seda la rivolta", "Il passaggio segreto" },
    },
    plPL = {
        quest = { "Latarnie we mgle", "Zaginiony posłaniec", "Ślady przy młynie", "Ostatnia nocna straż" },
        dungeon = { "Klucze strażnika", "List z celi numer siedem", "Stłum bunt", "Tajne przejście" },
    },
    ukUA = {
        quest = { "Ліхтарі в тумані", "Зниклий гонець", "Сліди біля млина", "Остання нічна варта" },
        dungeon = { "Ключі наглядача", "Лист із сьомої камери", "Придушіть бунт", "Таємний прохід" },
    },
}

FellowService.DEMO_ZONES = {
    enUS = { "Badlands", "Uldaman", "Stranglethorn Vale", "Tanaris", "Westfall", "The Deadmines" },
    deDE = { "Ödland", "Uldaman", "Schlingendorntal", "Tanaris", "Westfall", "Die Todesminen" },
    esES = { "Tierras Inhóspitas", "Uldaman", "Vega de Tuercespina", "Tanaris", "Páramos de Poniente", "Minas de la Muerte" },
    frFR = { "Terres ingrates", "Uldaman", "Vallée de Strangleronce", "Tanaris", "Marche de l'Ouest", "Les Mortemines" },
    itIT = { "Maleterre", "Uldaman", "Valle di Rovotorto", "Tanaris", "Marche Occidentali", "Miniere della Morte" },
    plPL = { "Badlands", "Uldaman", "Stranglethorn Vale", "Tanaris", "Westfall", "The Deadmines" },
    ukUA = { "Badlands", "Uldaman", "Stranglethorn Vale", "Tanaris", "Westfall", "The Deadmines" },
}
-- Bosses of the two dungeons above (zones 2 and 6); bosses elsewhere stay unnamed, as in a raid.
FellowService.DEMO_BOSSES = {
    enUS = { [2] = { "Revelosh", "Ironaya", "Archaedas" }, [6] = { "Rhahk'Zor", "Edwin VanCleef" } },
    deDE = { [2] = { "Revelosh", "Ironaya", "Archaedas" }, [6] = { "Rhahk'Zor", "Edwin van Cleef" } },
    esES = { [2] = { "Revelosh", "Ironaya", "Archaedas" }, [6] = { "Rhahk'Zor", "Edwin VanCleef" } },
    frFR = { [2] = { "Revelosh", "Ironaya", "Archaedas" }, [6] = { "Rhahk'Zor", "Edwin VanCleef" } },
    itIT = { [2] = { "Revelosh", "Ironaya", "Archaedas" }, [6] = { "Rhahk'Zor", "Edwin VanCleef" } },
    plPL = { [2] = { "Revelosh", "Ironaya", "Archaedas" }, [6] = { "Rhahk'Zor", "Edwin VanCleef" } },
    ukUA = { [2] = { "Revelosh", "Ironaya", "Archaedas" }, [6] = { "Rhahk'Zor", "Edwin VanCleef" } },
}
FellowService.DEMO_PEOPLE = {
    enUS = { "Mira Stormfeather", "Borin Ironbeard", "Lysa Morningdew", "Kael Thornwood", "Tomas Greywind", "Ena Silverbrook" },
    deDE = { "Mira Sturmfeder", "Borin Eisenbart", "Lysa Morgentau", "Kael Dornhain", "Tomas Grauwind", "Ena Silberquell" },
    esES = { "Mira Plumatormenta", "Borin Barbahierro", "Lysa Rocíoalba", "Kael Bosquespina", "Tomas Vientogrís", "Ena Arroyoplata" },
    frFR = { "Mira Plume-d'orage", "Borin Barbe-de-fer", "Lysa Rosée-du-matin", "Kael Bois-d'épine", "Tomas Vent-gris", "Ena Source-d'argent" },
    itIT = { "Mira Piumatempesta", "Borin Barbaferrea", "Lysa Rugiadalba", "Kael Boscospino", "Tomas Ventogrigio", "Ena Rivargento" },
    plPL = { "Mira Burzowe Pióro", "Borin Żelazna Broda", "Lysa Poranna Rosa", "Kael Ciernisty Bór", "Tomas Szary Wicher", "Ena Srebrny Potok" },
    ukUA = { "Міра Бурепер", "Борін Залізнобород", "Ліса Ранкороса", "Каель Терногай", "Томас Сивовій", "Ена Срібнострум" },
}
