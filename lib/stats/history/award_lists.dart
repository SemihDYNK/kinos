/// Listes embarquées des prix portés par les tickets, avec celles de
/// `season_lists.dart` (Oscar, Palme d'or) : Jellyfin ne connaît pas les
/// récompenses. À compléter après chaque cérémonie, en changeant alors la
/// version de `SeanceCacheStore`, sinon les tickets déjà lus gardent leur
/// ancien résultat.
library;

/// César du meilleur film depuis le premier (1976). `année de la cérémonie`,
/// puis les titres (français, anglais) séparés par `|` ; le film est de
/// l'année d'avant. Deux lauréats en 1984.
const cesarBestFilm = <(int, String)>[
  (1976, 'Le Vieux Fusil|The Old Gun'),
  (1977, 'Monsieur Klein|Mr. Klein'),
  (1978, 'Providence'),
  (1979, "L'Argent des autres|Other People's Money"),
  (1980, 'Tess'),
  (1981, 'Le Dernier Métro|The Last Metro'),
  (1982, 'La Guerre du feu|Quest for Fire'),
  (1983, 'La Balance'),
  (1984, 'Le Bal'),
  (1984, 'À nos amours'),
  (1985, 'Les Ripoux|My New Partner'),
  (1986, 'Trois hommes et un couffin|Three Men and a Cradle'),
  (1987, 'Thérèse'),
  (1988, 'Au revoir les enfants|Goodbye, Children'),
  (1989, 'Camille Claudel'),
  (1990, 'Trop belle pour toi|Too Beautiful for You'),
  (1991, 'Cyrano de Bergerac'),
  (1992, 'Tous les matins du monde|All the Mornings of the World'),
  (1993, 'Les Nuits fauves|Savage Nights'),
  (1994, 'Smoking / No Smoking|Smoking|No Smoking'),
  (1995, 'Les Roseaux sauvages|Wild Reeds'),
  (1996, 'La Haine'),
  (1997, 'Ridicule'),
  (1998, 'On connaît la chanson|Same Old Song'),
  (1999, 'La Vie rêvée des anges|The Dreamlife of Angels'),
  (2000, 'Vénus Beauté (Institut)|Venus Beauty Institute|Venus Beauty Salon'),
  (2001, 'Le Goût des autres|The Taste of Others'),
  (2002, "Le Fabuleux Destin d'Amélie Poulain|Amélie"),
  (2003, 'Le Pianiste|The Pianist'),
  (2004, 'Les Invasions barbares|The Barbarian Invasions'),
  (2005, "L'Esquive|Games of Love and Chance"),
  (2006, "De battre mon cœur s'est arrêté|The Beat That My Heart Skipped"),
  (2007, 'Lady Chatterley'),
  (2008, 'La Graine et le Mulet|The Secret of the Grain|Couscous'),
  (2009, 'Séraphine'),
  (2010, 'Un prophète|A Prophet'),
  (2011, 'Des hommes et des dieux|Of Gods and Men'),
  (2012, 'The Artist'),
  (2013, 'Amour'),
  (2014, 'Les Garçons et Guillaume, à table !|Me, Myself and Mum'),
  (2015, 'Timbuktu'),
  (2016, 'Fatima'),
  (2017, 'Elle'),
  (2018, '120 battements par minute|BPM (Beats per Minute)'),
  (2019, "Jusqu'à la garde|Custody"),
  (2020, 'Les Misérables'),
  (2021, 'Adieu les cons|Bye Bye Morons'),
  (2022, 'Illusions perdues|Lost Illusions'),
  (2023, 'La Nuit du 12|The Night of the 12th'),
  (2024, "Anatomie d'une chute|Anatomy of a Fall"),
  (2025, 'Emilia Pérez'),
  (2026, "L'Attachement|The Ties That Bind Us"),
];

/// Les catégories d'Emmy retenues.
enum EmmyCategory {
  drama('Série dramatique'),
  comedy('Comédie'),
  limited('Mini-série');

  const EmmyCategory(this.label);
  final String label;
}

/// Une série primée : son identifiant TMDB (sûr dans toutes les langues), son
/// titre anglais et l'année de ses débuts (repli sans identifiant), puis
/// chaque prix, `année de la cérémonie` et `saison`.
typedef EmmySeries = ({
  int? tmdb,
  String title,
  int since,
  EmmyCategory category,
  List<(int, int)> wins,
});

const _drama = EmmyCategory.drama;
const _comedy = EmmyCategory.comedy;
const _limited = EmmyCategory.limited;

/// Emmy de la meilleure série dramatique, comique et mini-série depuis 1970.
/// Les téléfilms primés comme mini-séries n'ont pas de saison : ils n'y sont
/// pas.
// dart format off
const emmySeries = <EmmySeries>[
  (
    tmdb: 3213,
    title: 'Marcus Welby, M.D.',
    since: 1969,
    category: _drama,
    wins: [(1970, 1)]
  ),
  (
    tmdb: 14346,
    title: 'The Bold Ones: The Senator',
    since: 1970,
    category: _drama,
    wins: [(1971, 1)]
  ),
  (
    tmdb: 1103,
    title: 'Elizabeth R',
    since: 1971,
    category: _drama,
    wins: [(1972, 1)]
  ),
  (
    tmdb: 5021,
    title: 'The Waltons',
    since: 1972,
    category: _drama,
    wins: [(1973, 1)]
  ),
  (
    tmdb: 492,
    title: 'Upstairs, Downstairs',
    since: 1971,
    category: _drama,
    wins: [(1974, 1), (1974, 2), (1975, 3), (1977, 5)]
  ),
  (
    tmdb: 492,
    title: 'Upstairs, Downstairs',
    since: 1971,
    category: _limited,
    wins: [(1976, 4)]
  ),
  (
    tmdb: 9855,
    title: 'Police Story',
    since: 1973,
    category: _drama,
    wins: [(1976, 3)]
  ),
  (
    tmdb: 954,
    title: 'The Rockford Files',
    since: 1974,
    category: _drama,
    wins: [(1978, 4)]
  ),
  (
    tmdb: 480,
    title: 'Lou Grant',
    since: 1977,
    category: _drama,
    wins: [(1979, 2), (1980, 3)]
  ),
  (
    tmdb: 3828,
    title: 'Hill Street Blues',
    since: 1981,
    category: _drama,
    wins: [(1981, 1), (1982, 2), (1983, 3), (1984, 4)]
  ),
  (
    tmdb: 4223,
    title: 'Cagney & Lacey',
    since: 1982,
    category: _drama,
    wins: [(1985, 4), (1986, 5)]
  ),
  (
    tmdb: 732,
    title: 'L.A. Law',
    since: 1986,
    category: _drama,
    wins: [(1987, 1), (1989, 3), (1990, 4), (1991, 5)]
  ),
  (
    tmdb: 1448,
    title: 'Thirtysomething',
    since: 1987,
    category: _drama,
    wins: [(1988, 1)]
  ),
  (
    tmdb: 4396,
    title: 'Northern Exposure',
    since: 1990,
    category: _drama,
    wins: [(1992, 3)]
  ),
  (
    tmdb: 206,
    title: 'Picket Fences',
    since: 1992,
    category: _drama,
    wins: [(1993, 1), (1994, 2)]
  ),
  (
    tmdb: 194,
    title: 'NYPD Blue',
    since: 1993,
    category: _drama,
    wins: [(1995, 2)]
  ),
  (tmdb: 4588, title: 'ER', since: 1994, category: _drama, wins: [(1996, 2)]),
  (
    tmdb: 549,
    title: 'Law & Order',
    since: 1990,
    category: _drama,
    wins: [(1997, 7)]
  ),
  (
    tmdb: 3050,
    title: 'The Practice',
    since: 1997,
    category: _drama,
    wins: [(1998, 2), (1999, 3)]
  ),
  (
    tmdb: 688,
    title: 'The West Wing',
    since: 1999,
    category: _drama,
    wins: [(2000, 1), (2001, 2), (2002, 3), (2003, 4)]
  ),
  (
    tmdb: 1398,
    title: 'The Sopranos',
    since: 1999,
    category: _drama,
    wins: [(2004, 5), (2007, 6)]
  ),
  (tmdb: 4607, title: 'Lost', since: 2004, category: _drama, wins: [(2005, 1)]),
  (tmdb: 1973, title: '24', since: 2001, category: _drama, wins: [(2006, 5)]),
  (
    tmdb: 1104,
    title: 'Mad Men',
    since: 2007,
    category: _drama,
    wins: [(2008, 1), (2009, 2), (2010, 3), (2011, 4)]
  ),
  (
    tmdb: 1407,
    title: 'Homeland',
    since: 2011,
    category: _drama,
    wins: [(2012, 1)]
  ),
  (
    tmdb: 1396,
    title: 'Breaking Bad',
    since: 2008,
    category: _drama,
    wins: [(2013, 5), (2014, 5)]
  ),
  (
    tmdb: 1399,
    title: 'Game of Thrones',
    since: 2011,
    category: _drama,
    wins: [(2015, 5), (2016, 6), (2018, 7), (2019, 8)]
  ),
  (
    tmdb: 69478,
    title: "The Handmaid's Tale",
    since: 2017,
    category: _drama,
    wins: [(2017, 1)]
  ),
  (
    tmdb: 76331,
    title: 'Succession',
    since: 2018,
    category: _drama,
    wins: [(2020, 2), (2022, 3), (2023, 4)]
  ),
  (
    tmdb: 65494,
    title: 'The Crown',
    since: 2016,
    category: _drama,
    wins: [(2021, 4)]
  ),
  (
    tmdb: 126308,
    title: 'Shōgun',
    since: 2024,
    category: _drama,
    wins: [(2024, 1)]
  ),
  (
    tmdb: 250307,
    title: 'The Pitt',
    since: 2025,
    category: _drama,
    wins: [(2025, 1), (2026, 2)]
  ),
  (
    tmdb: null,
    title: 'My World and Welcome to It',
    since: 1969,
    category: _comedy,
    wins: [(1970, 1)]
  ),
  (
    tmdb: 1922,
    title: 'All in the Family',
    since: 1971,
    category: _comedy,
    wins: [(1971, 1), (1972, 2), (1973, 3), (1978, 8)]
  ),
  (
    tmdb: 918,
    title: 'M*A*S*H',
    since: 1972,
    category: _comedy,
    wins: [(1974, 2)]
  ),
  (
    tmdb: 2962,
    title: 'The Mary Tyler Moore Show',
    since: 1970,
    category: _comedy,
    wins: [(1975, 5), (1976, 6), (1977, 7)]
  ),
  (
    tmdb: 2251,
    title: 'Taxi',
    since: 1978,
    category: _comedy,
    wins: [(1979, 1), (1980, 2), (1981, 3)]
  ),
  (
    tmdb: 3253,
    title: 'Barney Miller',
    since: 1975,
    category: _comedy,
    wins: [(1982, 8)]
  ),
  (
    tmdb: 141,
    title: 'Cheers',
    since: 1982,
    category: _comedy,
    wins: [(1983, 1), (1984, 2), (1989, 7), (1991, 9)]
  ),
  (
    tmdb: 1759,
    title: 'The Cosby Show',
    since: 1984,
    category: _comedy,
    wins: [(1985, 1)]
  ),
  (
    tmdb: 1678,
    title: 'The Golden Girls',
    since: 1985,
    category: _comedy,
    wins: [(1986, 1), (1987, 2)]
  ),
  (
    tmdb: 4500,
    title: 'The Wonder Years',
    since: 1988,
    category: _comedy,
    wins: [(1988, 1)]
  ),
  (
    tmdb: 3219,
    title: 'Murphy Brown',
    since: 1988,
    category: _comedy,
    wins: [(1990, 2), (1992, 4)]
  ),
  (
    tmdb: 1400,
    title: 'Seinfeld',
    since: 1989,
    category: _comedy,
    wins: [(1993, 4)]
  ),
  (
    tmdb: 3452,
    title: 'Frasier',
    since: 1993,
    category: _comedy,
    wins: [(1994, 1), (1995, 2), (1996, 3), (1997, 4), (1998, 5)]
  ),
  (
    tmdb: 1480,
    title: 'Ally McBeal',
    since: 1997,
    category: _comedy,
    wins: [(1999, 2)]
  ),
  (
    tmdb: 4454,
    title: 'Will & Grace',
    since: 1998,
    category: _comedy,
    wins: [(2000, 2)]
  ),
  (
    tmdb: 105,
    title: 'Sex and the City',
    since: 1998,
    category: _comedy,
    wins: [(2001, 3)]
  ),
  (
    tmdb: 1668,
    title: 'Friends',
    since: 1994,
    category: _comedy,
    wins: [(2002, 8)]
  ),
  (
    tmdb: 2140,
    title: 'Everybody Loves Raymond',
    since: 1996,
    category: _comedy,
    wins: [(2003, 7), (2005, 9)]
  ),
  (
    tmdb: 4589,
    title: 'Arrested Development',
    since: 2003,
    category: _comedy,
    wins: [(2004, 1)]
  ),
  (
    tmdb: 2316,
    title: 'The Office',
    since: 2005,
    category: _comedy,
    wins: [(2006, 2)]
  ),
  (
    tmdb: 4608,
    title: '30 Rock',
    since: 2006,
    category: _comedy,
    wins: [(2007, 1), (2008, 2), (2009, 3)]
  ),
  (
    tmdb: 1421,
    title: 'Modern Family',
    since: 2009,
    category: _comedy,
    wins: [(2010, 1), (2011, 2), (2012, 3), (2013, 4), (2014, 5)]
  ),
  (
    tmdb: 2947,
    title: 'Veep',
    since: 2012,
    category: _comedy,
    wins: [(2015, 4), (2016, 5), (2017, 6)]
  ),
  (
    tmdb: 70796,
    title: 'The Marvelous Mrs. Maisel',
    since: 2017,
    category: _comedy,
    wins: [(2018, 1)]
  ),
  (
    tmdb: 67070,
    title: 'Fleabag',
    since: 2016,
    category: _comedy,
    wins: [(2019, 2)]
  ),
  (
    tmdb: null,
    title: "Schitt's Creek",
    since: 2015,
    category: _comedy,
    wins: [(2020, 6)]
  ),
  (
    tmdb: 97546,
    title: 'Ted Lasso',
    since: 2020,
    category: _comedy,
    wins: [(2021, 1), (2022, 2)]
  ),
  (
    tmdb: 136315,
    title: 'The Bear',
    since: 2022,
    category: _comedy,
    wins: [(2023, 1)]
  ),
  (
    tmdb: 124101,
    title: 'Hacks',
    since: 2021,
    category: _comedy,
    wins: [(2024, 3)]
  ),
  (
    tmdb: 247767,
    title: 'The Studio',
    since: 2025,
    category: _comedy,
    wins: [(2025, 1)]
  ),
  (
    tmdb: 270476,
    title: "Widow's Bay",
    since: 2026,
    category: _comedy,
    wins: [(2026, 1)]
  ),
  (
    tmdb: null,
    title: 'Columbo',
    since: 1971,
    category: _limited,
    wins: [(1974, 3)]
  ),
  (
    tmdb: 13555,
    title: 'Roots',
    since: 1977,
    category: _limited,
    wins: [(1977, 1)]
  ),
  (
    tmdb: 15571,
    title: 'Holocaust',
    since: 1978,
    category: _limited,
    wins: [(1978, 1)]
  ),
  (
    tmdb: 13436,
    title: 'Roots: The Next Generations',
    since: 1979,
    category: _limited,
    wins: [(1979, 1)]
  ),
  (
    tmdb: 12209,
    title: 'Edward & Mrs. Simpson',
    since: 1978,
    category: _limited,
    wins: [(1980, 1)]
  ),
  (
    tmdb: 13862,
    title: 'Shōgun',
    since: 1980,
    category: _limited,
    wins: [(1981, 1)]
  ),
  (
    tmdb: 6479,
    title: 'Marco Polo',
    since: 1982,
    category: _limited,
    wins: [(1982, 1)]
  ),
  (
    tmdb: 3591,
    title: 'The Jewel in the Crown',
    since: 1984,
    category: _limited,
    wins: [(1985, 1)]
  ),
  (
    tmdb: 20753,
    title: 'Peter the Great',
    since: 1986,
    category: _limited,
    wins: [(1986, 1)]
  ),
  (
    tmdb: 32675,
    title: 'War and Remembrance',
    since: 1988,
    category: _limited,
    wins: [(1989, 1)]
  ),
  (
    tmdb: 2583,
    title: 'Prime Suspect',
    since: 1991,
    category: _limited,
    wins: [(1993, 2), (1994, 3), (1997, 5)]
  ),
  (
    tmdb: 13675,
    title: "Gulliver's Travels",
    since: 1996,
    category: _limited,
    wins: [(1996, 1)]
  ),
  (
    tmdb: 3556,
    title: 'From the Earth to the Moon',
    since: 1998,
    category: _limited,
    wins: [(1998, 1)]
  ),
  (
    tmdb: 14531,
    title: 'The Corner',
    since: 2000,
    category: _limited,
    wins: [(2000, 1)]
  ),
  (
    tmdb: 4613,
    title: 'Band of Brothers',
    since: 2001,
    category: _limited,
    wins: [(2002, 1)]
  ),
  (
    tmdb: 2432,
    title: 'Taken',
    since: 2002,
    category: _limited,
    wins: [(2003, 1)]
  ),
  (
    tmdb: 11245,
    title: 'Angels in America',
    since: 2003,
    category: _limited,
    wins: [(2004, 1)]
  ),
  (
    tmdb: 13291,
    title: 'Elizabeth I',
    since: 2005,
    category: _limited,
    wins: [(2006, 1)]
  ),
  (
    tmdb: 20056,
    title: 'Broken Trail',
    since: 2006,
    category: _limited,
    wins: [(2007, 1)]
  ),
  (
    tmdb: 15114,
    title: 'John Adams',
    since: 2008,
    category: _limited,
    wins: [(2008, 1)]
  ),
  (
    tmdb: 13561,
    title: 'Little Dorrit',
    since: 2008,
    category: _limited,
    wins: [(2009, 1)]
  ),
  (
    tmdb: 16997,
    title: 'The Pacific',
    since: 2010,
    category: _limited,
    wins: [(2010, 1)]
  ),
  (
    tmdb: 33907,
    title: 'Downton Abbey',
    since: 2010,
    category: _limited,
    wins: [(2011, 1)]
  ),
  (
    tmdb: 60622,
    title: 'Fargo',
    since: 2014,
    category: _limited,
    wins: [(2014, 1)]
  ),
  (
    tmdb: 61585,
    title: 'Olive Kitteridge',
    since: 2014,
    category: _limited,
    wins: [(2015, 1)]
  ),
  (
    tmdb: 64513,
    title: 'American Crime Story',
    since: 2016,
    category: _limited,
    wins: [(2016, 1), (2018, 2)]
  ),
  (
    tmdb: 66292,
    title: 'Big Little Lies',
    since: 2017,
    category: _limited,
    wins: [(2017, 1)]
  ),
  (
    tmdb: 87108,
    title: 'Chernobyl',
    since: 2019,
    category: _limited,
    wins: [(2019, 1)]
  ),
  (
    tmdb: 79788,
    title: 'Watchmen',
    since: 2019,
    category: _limited,
    wins: [(2020, 1)]
  ),
  (
    tmdb: 87739,
    title: "The Queen's Gambit",
    since: 2020,
    category: _limited,
    wins: [(2021, 1)]
  ),
  (
    tmdb: 111803,
    title: 'The White Lotus',
    since: 2021,
    category: _limited,
    wins: [(2022, 1)]
  ),
  (
    tmdb: 154385,
    title: 'Beef',
    since: 2023,
    category: _limited,
    wins: [(2023, 1)]
  ),
  (
    tmdb: 241259,
    title: 'Baby Reindeer',
    since: 2024,
    category: _limited,
    wins: [(2024, 1)]
  ),
  (
    tmdb: 249042,
    title: 'Adolescence',
    since: 2025,
    category: _limited,
    wins: [(2025, 1)]
  ),
  (
    tmdb: 206828,
    title: 'DTF St. Louis',
    since: 2026,
    category: _limited,
    wins: [(2026, 1)]
  ),
];
// dart format on
