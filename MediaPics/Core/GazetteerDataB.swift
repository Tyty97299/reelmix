import Foundation

/// Part two of the bundled offline gazetteer (Africa, Middle East, Asia, Oceania).
enum GazetteerDataB {
    static let raw = """
Marrakesh|Morocco|MA|31.630|-7.981|Marrakech,Morocco,Maroc
Casablanca|Morocco|MA|33.573|-7.590|Rabat
Algiers|Algeria|DZ|36.754|3.059|Algeria,Alger
Tunis|Tunisia|TN|36.807|10.181|Tunisia
Cairo|Egypt|EG|30.044|31.236|Egypt,Giza
Luxor|Egypt|EG|25.687|32.640|Aswan,Nile
Cape Town|South Africa|ZA|-33.925|18.424|South Africa,Kaapstad
Johannesburg|South Africa|ZA|-26.204|28.047|Kruger,Safari
Nairobi|Kenya|KE|-1.292|36.822|Kenya,Maasai Mara
Mombasa|Kenya|KE|-4.043|39.668|Diani,Kenya Coast
Addis Ababa|Ethiopia|ET|9.030|38.740|Ethiopia
Lagos|Nigeria|NG|6.524|3.379|Nigeria,Abuja
Accra|Ghana|GH|5.604|-0.187|Ghana
Dakar|Senegal|SN|14.716|-17.467|Senegal
Dar es Salaam|Tanzania|TZ|-6.792|39.208|Zanzibar,Tanzania
Arusha|Tanzania|TZ|-3.387|36.683|Serengeti,Kilimanjaro
Kampala|Uganda|UG|0.348|32.583|Uganda
Kigali|Rwanda|RW|-1.944|30.062|Rwanda
Port Louis|Mauritius|MU|-20.161|57.501|Mauritius,Maurice
Antananarivo|Madagascar|MG|-18.879|47.508|Madagascar
Victoria|Seychelles|SC|-4.619|55.452|Seychelles
Tel Aviv|Israel|IL|32.085|34.782|Israel,Jerusalem
Jerusalem|Israel|IL|31.769|35.214|Israel
Dubai|United Arab Emirates|AE|25.205|55.271|UAE,United Arab Emirates
Abu Dhabi|United Arab Emirates|AE|24.454|54.377|UAE
Doha|Qatar|QA|25.285|51.531|Qatar
Riyadh|Saudi Arabia|SA|24.713|46.675|Saudi Arabia,Jeddah
Jeddah|Saudi Arabia|SA|21.485|39.192|Mecca,Red Sea
Amman|Jordan|JO|31.954|35.911|Jordan,Petra,Wadi Rum
Beirut|Lebanon|LB|33.893|35.502|Lebanon
Muscat|Oman|OM|23.588|58.408|Oman
Baghdad|Iraq|IQ|33.315|44.366|Iraq
Tehran|Iran|IR|35.689|51.389|Iran
Tokyo|Japan|JP|35.676|139.650|Japan,Nippon
Kyoto|Japan|JP|35.012|135.768|Kansai,Osaka,Nara
Osaka|Japan|JP|34.694|135.502|Kansai
Sapporo|Japan|JP|43.062|141.354|Hokkaido
Seoul|South Korea|KR|37.567|126.978|Korea,South Korea,Seoul
Busan|South Korea|KR|35.180|129.075|Busan,Jeju
Beijing|China|CN|39.904|116.407|China,Peking
Shanghai|China|CN|31.230|121.474|China
Hong Kong|Hong Kong|HK|22.319|114.169|Hongkong,HK
Taipei|Taiwan|TW|25.033|121.565|Taiwan
Bangkok|Thailand|TH|13.756|100.502|Thailand,Chiang Mai
Phuket|Thailand|TH|7.881|98.392|Krabi,Phi Phi,Thailand
Chiang Mai|Thailand|TH|18.788|98.985|Thailand
Singapore|Singapore|SG|1.352|103.820|Singapore
Kuala Lumpur|Malaysia|MY|3.139|101.687|Malaysia,Langkawi,Penang
Bali|Indonesia|ID|-8.409|115.189|Ubud,Seminyak,Canggu,Indonesia
Jakarta|Indonesia|ID|-6.208|106.846|Indonesia
Manila|Philippines|PH|14.599|120.984|Philippines,Palawan,Boracay
Cebu|Philippines|PH|10.317|123.891|Cebu,Palawan,Boracay
Hanoi|Vietnam|VN|21.028|105.834|Vietnam,Halong Bay
Ho Chi Minh City|Vietnam|VN|10.823|106.630|Saigon,Ho Chi Minh
Da Nang|Vietnam|VN|16.055|108.202|Hoi An,Da Nang
Siem Reap|Cambodia|KH|13.367|103.844|Cambodia,Angkor
Phnom Penh|Cambodia|KH|11.556|104.928|Cambodia
Vientiane|Laos|LA|17.975|102.633|Laos
Yangon|Myanmar|MM|16.866|96.195|Myanmar,Burma
Dhaka|Bangladesh|BD|23.811|90.413|Bangladesh
New Delhi|India|IN|28.614|77.209|Delhi,India
Mumbai|India|IN|19.076|72.878|Bombay,India
Goa|India|IN|15.299|74.124|India
Bengaluru|India|IN|12.972|77.594|Bangalore,India
Jaipur|India|IN|26.912|75.787|Rajasthan,India
Kathmandu|Nepal|NP|27.717|85.324|Nepal,Everest
Colombo|Sri Lanka|LK|6.927|79.861|Sri Lanka
Malé|Maldives|MV|4.175|73.509|Maldives
Tashkent|Uzbekistan|UZ|41.299|69.240|Uzbekistan,Samarkand
Samarkand|Uzbekistan|UZ|39.627|66.975|Uzbekistan
Almaty|Kazakhstan|KZ|43.238|76.889|Kazakhstan
Baku|Azerbaijan|AZ|40.409|49.867|Azerbaijan
Tbilisi|Georgia|GE|41.716|44.783|Tbilisi,Georgia Country
Yerevan|Armenia|AM|40.179|44.499|Armenia
Colombo|Sri Lanka|LK|6.927|79.861|Ceylon
Sydney|Australia|AU|-33.869|151.209|New South Wales,Australia
Melbourne|Australia|AU|-37.814|144.963|Victoria
Brisbane|Australia|AU|-27.470|153.028|Gold Coast,Queensland
Cairns|Australia|AU|-16.920|145.772|Great Barrier Reef
Perth|Australia|AU|-31.950|115.860|Western Australia
Auckland|New Zealand|NZ|-36.849|174.763|New Zealand,Aotearoa
Queenstown|New Zealand|NZ|-45.031|168.663|Milford Sound
Wellington|New Zealand|NZ|-41.287|174.776|New Zealand
Suva|Fiji|FJ|-18.141|178.442|Fiji
Nadi|Fiji|FJ|-17.776|177.435|Denarau,Fiji
Papeete|French Polynesia|PF|-17.537|-149.569|Tahiti,Bora Bora,Moorea,French Polynesia
Noumea|New Caledonia|NC|-22.276|166.458|New Caledonia,Nouméa
Port Moresby|Papua New Guinea|PG|-9.443|147.180|Papua New Guinea
Apia|Samoa|WS|-13.834|-171.769|Samoa
Nuku'alofa|Tonga|TO|-21.139|-175.205|Tonga
"""
}
