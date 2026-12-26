import Foundation

/// Bundled offline gazetteer data: name | country | code | latitude | longitude | aliases | region | area.
/// The region and area columns are optional at the end of a row.
/// Part one covers the Americas and Europe. Part two covers Africa, the Middle East, Asia and Oceania.
enum GazetteerData {
    static let table: String = rawA + "\n" + GazetteerDataB.raw

    private static let rawA = """
Fort-de-France|Martinique|MQ|14.616|-61.059|Martinique,MQ,FDF
Pointe-à-Pitre|Guadeloupe|GP|16.241|-61.534|Guadeloupe,GP,Basse-Terre
Cayenne|French Guiana|GF|4.922|-52.313|Guyane,GF
Saint-Denis|Réunion|RE|-20.882|55.450|Reunion,La Reunion,RE
Paris|France|FR|48.857|2.352|Île-de-France,Ile-de-France
Marseille|France|FR|43.296|5.370|Provence,Aix-en-Provence,Côte d'Azur,French Riviera
Lyon|France|FR|45.764|4.836|Auvergne-Rhône-Alpes
Bordeaux|France|FR|44.838|-0.579|Nouvelle-Aquitaine
Toulouse|France|FR|43.604|1.444|Occitanie
Nantes|France|FR|47.218|-1.554|Brittany,Bretagne
Strasbourg|France|FR|48.573|7.752|Alsace
Lille|France|FR|50.629|3.057|Nord
Ajaccio|France|FR|41.919|8.739|Corsica,Corse
Montréal|Canada|CA|45.502|-73.567|Montreal,Quebec,Québec
Toronto|Canada|CA|43.653|-79.383|Ontario
Vancouver|Canada|CA|49.283|-123.121|British Columbia
New York|United States|US|40.713|-74.006|NYC,New York City,Manhattan,New York State|New York|New York City
Los Angeles|United States|US|34.052|-118.244|LA,California,SoCal
San Francisco|United States|US|37.775|-122.419|San Francisco Bay
Miami|United States|US|25.762|-80.192|Florida,South Beach|Florida|Miami-Dade County
Boca Raton|United States|US|26.368|-80.128|Boca Raton,FL|Florida|Palm Beach County
Orlando|United States|US|28.538|-81.379|Walt Disney World
Chicago|United States|US|41.878|-87.630|Illinois
Boston|United States|US|42.360|-71.058|Massachusetts
Washington|United States|US|38.907|-77.037|Washington DC,District of Columbia
Seattle|United States|US|47.606|-122.332|Washington State
Las Vegas|United States|US|36.170|-115.140|Nevada
Denver|United States|US|39.739|-104.990|Colorado
Austin|United States|US|30.267|-97.743|Texas
Houston|United States|US|29.760|-95.370|Texas
Atlanta|United States|US|33.749|-84.388|Georgia
Honolulu|United States|US|21.307|-157.858|Hawaii,Oahu,Waikiki
Anchorage|United States|US|61.218|-149.900|Alaska
San Juan|Puerto Rico|PR|18.466|-66.106|Puerto Rico,PR
Havana|Cuba|CU|23.113|-82.366|Cuba,La Habana
Santo Domingo|Dominican Republic|DO|18.486|-69.931|Dominican Republic,Punta Cana
Kingston|Jamaica|JM|17.971|-76.793|Jamaica,Montego Bay,Negril
Nassau|Bahamas|BS|25.045|-77.355|Bahamas,Exuma
Bridgetown|Barbados|BB|13.097|-59.614|Barbados
Port of Spain|Trinidad and Tobago|TT|10.660|-61.501|Trinidad,Tobago
Mexico City|Mexico|MX|19.433|-99.133|México,Mexico DF,CDMX
Cancún|Mexico|MX|21.161|-86.851|Cancun,Tulum,Riviera Maya,Quintana Roo
Guadalajara|Mexico|MX|20.659|-103.349|Jalisco
Guatemala City|Guatemala|GT|14.634|-90.507|Antigua Guatemala
San José|Costa Rica|CR|9.928|-84.091|Costa Rica,San Jose
Panama City|Panama|PA|8.983|-79.520|Panama
Bogotá|Colombia|CO|4.711|-74.072|Bogota,Medellín,Medellin
Cartagena|Colombia|CO|10.391|-75.479|Colombia
Caracas|Venezuela|VE|10.480|-66.904|Venezuela
Quito|Ecuador|EC|-0.181|-78.467|Ecuador,Galápagos,Galapagos
Lima|Peru|PE|-12.046|-77.043|Perú,Peru
Cusco|Peru|PE|-13.532|-71.967|Cuzco,Machu Picchu
La Paz|Bolivia|BO|-16.490|-68.119|Bolivia,Uyuni
Santiago|Chile|CL|-33.449|-70.669|Chile,Patagonia
Buenos Aires|Argentina|AR|-34.604|-58.382|Argentina,Patagonia
Montevideo|Uruguay|UY|-34.901|-56.164|Uruguay,Punta del Este
Asunción|Paraguay|PY|-25.264|-57.576|Paraguay,Asuncion
São Paulo|Brazil|BR|-23.551|-46.633|Sao Paulo,Brasil,Brazil
Rio de Janeiro|Brazil|BR|-22.907|-43.173|Rio,Rio de Janiero
Brasília|Brazil|BR|-15.794|-47.882|Brasilia,Distrito Federal
Salvador|Brazil|BR|-12.977|-38.501|Bahia
Manaus|Brazil|BR|-3.119|-60.022|Amazon,Amazonas,Amazônia
London|United Kingdom|GB|51.507|-0.128|England,UK,United Kingdom,Great Britain
Manchester|United Kingdom|GB|53.480|-2.242|Lancashire
Edinburgh|United Kingdom|GB|55.953|-3.188|Scotland
Glasgow|United Kingdom|GB|55.864|-4.252|Scotland
Cardiff|United Kingdom|GB|51.481|-3.179|Wales
Dublin|Ireland|IE|53.350|-6.260|Éire,Ireland
Lisbon|Portugal|PT|38.722|-9.139|Lisboa,Portugal
Porto|Portugal|PT|41.158|-8.629|Algarve,Faro
Madrid|Spain|ES|40.417|-3.703|España,Spain
Barcelona|Spain|ES|41.388|2.159|Catalonia,Catalunya,Costa Brava
Valencia|Spain|ES|39.470|-0.376|Comunidad Valenciana
Seville|Spain|ES|37.389|-5.984|Sevilla,Andalusia,Andalucía
Málaga|Spain|ES|36.721|-4.421|Malaga,Costa del Sol
Palma|Spain|ES|39.570|2.650|Mallorca,Majorca,Balearic Islands
Rome|Italy|IT|41.903|12.496|Roma,Italy,Italia
Milan|Italy|IT|45.464|9.190|Milano,Lombardy
Venice|Italy|IT|45.440|12.316|Venezia,Veneto
Florence|Italy|IT|43.770|11.256|Firenze,Tuscany,Toscana
Naples|Italy|IT|40.852|14.268|Napoli,Amalfi Coast,Capri,Positano,Amalfi
Palermo|Italy|IT|38.116|13.361|Sicily,Sicilia
Cortina d'Ampezzo|Italy|IT|46.540|12.136|Dolomites,Dolomiti
Berlin|Germany|DE|52.520|13.405|Deutschland,Germany
Munich|Germany|DE|48.135|11.582|München,Munich,Bavaria,Bayern
Hamburg|Germany|DE|53.551|9.994|Hamburg
Cologne|Germany|DE|50.938|6.960|Köln
Frankfurt|Germany|DE|50.110|8.682|Frankfurt am Main
Amsterdam|Netherlands|NL|52.370|4.895|Nederland,Holland,Netherlands
Rotterdam|Netherlands|NL|51.924|4.478|Rotterdam
Brussels|Belgium|BE|50.848|4.352|Bruxelles,Belgium,Bruges,Ghent
Zurich|Switzerland|CH|47.377|8.542|Zürich,Switzerland,Schweiz,Swiss Alps
Geneva|Switzerland|CH|46.204|6.143|Genève,Geneva
Interlaken|Switzerland|CH|46.686|7.863|Lauterbrunnen,Jungfrau
Vienna|Austria|AT|48.208|16.373|Wien,Austria,Österreich
Salzburg|Austria|AT|47.809|13.055|Hallstatt
Prague|Czechia|CZ|50.075|14.438|Praha,Prague,Czech Republic
Warsaw|Poland|PL|52.230|21.012|Warszawa,Poland,Polska
Kraków|Poland|PL|50.065|19.945|Krakow
Budapest|Hungary|HU|47.498|19.040|Hungary,Magyarország
Bucharest|Romania|RO|44.427|26.103|București,Romania,Transylvania
Sofia|Bulgaria|BG|42.698|23.322|Bulgaria
Athens|Greece|GR|37.984|23.728|Athina,Greece
Heraklion|Greece|GR|35.339|25.144|Crete,Santorini,Mykonos,Thessaloniki
Istanbul|Türkiye|TR|41.008|28.978|Turkey,Turkiye,Türkiye
Antalya|Türkiye|TR|36.897|30.713|Cappadocia
Stockholm|Sweden|SE|59.329|18.069|Sverige,Sweden
Oslo|Norway|NO|59.914|10.752|Norge,Norway
Bergen|Norway|NO|60.391|5.322|Tromsø,Tromso,Fiords
Copenhagen|Denmark|DK|55.676|12.568|København,Danmark,Denmark
Helsinki|Finland|FI|60.170|24.938|Suomi,Finland
Rovaniemi|Finland|FI|66.503|25.729|Lapland
Reykjavík|Iceland|IS|64.147|-21.943|Reykjavik,Iceland
Tallinn|Estonia|EE|59.437|24.754|Estonia
Riga|Latvia|LV|56.949|24.105|Latvia
Vilnius|Lithuania|LT|54.687|25.280|Lithuania
Kyiv|Ukraine|UA|50.450|30.523|Kiev,Ukraine
Moscow|Russia|RU|55.756|37.617|Москва,Russia
Belgrade|Serbia|RS|44.787|20.457|Beograd,Serbia
Zagreb|Croatia|HR|45.815|15.982|Hrvatska,Croatia
Dubrovnik|Croatia|HR|42.651|18.094|Dalmatia,Hvar,Split
Ljubljana|Slovenia|SI|46.056|14.506|Slovenia,Lake Bled
Sarajevo|Bosnia and Herzegovina|BA|43.856|18.413|Bosnia
Valletta|Malta|MT|35.899|14.514|Malta
Nicosia|Cyprus|CY|35.185|33.382|Cyprus
Luxembourg|Luxembourg|LU|49.611|6.130|Luxembourg City
"""
}
