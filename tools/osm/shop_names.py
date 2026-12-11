"""Fictional, Glasgow-flavoured business names for real shop locations.
Real brand names are never used (trademarks / Play Store), so every business
from the map data gets a made-up name that fits what kind of place it is."""
import random

# category id -> (sign colour (r,g,b), names)
KINDS = {
    "pub": ((0.12, 0.2, 0.14), [
        "The Drookit Dug", "The Scaffy's Arms", "The Wee Hauf", "The Steamie", "Big Rab's",
        "The Clatty Pat", "The Swally", "The Jaggy Thistle", "The Last Bus", "The Hen's Teeth",
        "The Boozer", "The Dear Green", "The Gallus Goose", "The Sair Heid", "The Wean & Pram",
        "The Hoachin' Hen", "The Clyde Puffer", "Malky's Bar", "The Stoatir", "The Heavy Heid"]),
    "chippy": ((0.05, 0.25, 0.5), [
        "The Codfather", "Frying Scotsman", "Batter Days", "Plaice Invaders", "The Salt Mine",
        "Supper Troopers", "A Fish Called Wanda's", "Oh My Cod", "The Deep Fried Mars", "Chip Off The Auld Block"]),
    "takeaway": ((0.6, 0.08, 0.06), [
        "Bombay Bad Boy", "Wok This Way", "Pizza The Action", "Naan Bread Fred", "Kebab Kingdom",
        "Curry Me Hame", "Saucy Sal's", "The Munchie Box", "Spice O' Life", "Golden Dragon Takeaway"]),
    "cafe": ((0.35, 0.22, 0.12), [
        "Bean There", "Grounds For Concern", "The Daily Grind", "Wee Cuppa", "Mugs & Rolls",
        "Square Sausage Cafe", "The Tattie Scone", "Brew Ha Ha", "Pieces", "Morning Rolls"]),
    "bakery": ((0.15, 0.25, 0.55), [
        "Gregor's Bakers", "Steak Bake City", "Pie Society", "The Crusty Cob", "Morning Rolls & Co",
        "The Yum Yum Tree", "Sausage Roll Central", "Empire Biscuit Bakery"]),
    "corner": ((0.75, 0.1, 0.1), [
        "Raj's Licensed Grocer", "Late Shop", "Messages", "Open All Hours", "The Wee Shop",
        "Bargain Booze & Bru", "Mo's Mini Market", "Scratchcard Central", "24/7 Ish", "Daily Messages"]),
    "bookies": ((0.1, 0.45, 0.2), [
        "Lady Luck", "Skint Bet", "Odds On", "The Wee Flutter", "Cert Bet", "Each Way Eddie's"]),
    "hair": ((0.7, 0.4, 0.6), [
        "Curl Up & Dye", "Hair Force One", "Fringe Benefits", "Barber Ella's", "Scissor Sisters",
        "Short Back & Sides", "The Mullet Club", "Cut Above", "Shear Madness", "Fade Away"]),
    "tanning": ((0.85, 0.45, 0.1), [
        "Moran's Bronze", "Tango Tan", "Glow Weegie", "Sun Kissed (Sort Of)", "Orange Is The New Bronze"]),
    "pharmacy": ((0.1, 0.55, 0.35), ["Chemist", "Wellbeing Chemist", "Dr. Rab's Remedies", "The Pharmacy"]),
    "bank": ((0.1, 0.2, 0.45), ["Bank of Caledonia", "Thistle Building Society", "Clydeside Savings", "Saltire Bank"]),
    "charity": ((0.45, 0.2, 0.55), ["Help The Aged Raffle", "Weans In Need", "Second Hand Rose", "Pre-Loved Pals"]),
    "fashion": ((0.08, 0.08, 0.1), [
        "Shell Suit Emporium", "Tracky Hut", "Gallus Garms", "Dress To Impress", "Boutique Weegie",
        "Stone Highland", "Burberry-ish", "The Kilt Kit Co"]),
    "phone": ((0.2, 0.3, 0.6), ["Phone Unlocking Done Here", "Fone Zone", "Cracked Screens R Us", "Mobile Mania"]),
    "nightclub": ((0.35, 0.05, 0.4), ["The Coffin Club", "Sub Sub", "Disco Biscuit", "Club Tropicana (Scotland)"]),
    "hotel": ((0.3, 0.3, 0.35), ["The Grand Central-ish", "Clyde View Lodge", "The Drunk Tank Inn", "Budget Beds"]),
    "shop": ((0.25, 0.25, 0.3), [
        "Pound Mania", "Everything's A Quid", "Discount Dan's", "The Bargain Bin", "Weegie Gifts",
        "Tartan Tat", "Clyde Hardware", "Tools & That", "Rab's Records", "Fags & Mags"]),
    "gym": ((0.2, 0.2, 0.2), ["Gains Brae", "Muscle Mary's", "Iron Bru Gym", "The Heavy Lifting Co"]),
}

TAX = {
    "pub": {"bar", "pub", "sports_bar", "beer_bar", "cocktail_bar", "irish_pub", "wine_bar", "lounge"},
    "chippy": {"fish_and_chips_restaurant", "fish_and_chips", "seafood_restaurant"},
    "takeaway": {"fast_food_restaurant", "pizza_restaurant", "indian_restaurant", "chinese_restaurant", "kebab_shop",
                 "burger_restaurant", "takeaway", "asian_restaurant", "restaurant", "casual_eatery", "thai_restaurant",
                 "italian_restaurant", "fried_chicken_restaurant", "mexican_restaurant", "sandwich_shop"},
    "cafe": {"cafe", "coffee_shop", "tea_room", "coffee_and_tea"},
    "bakery": {"bakery", "patisserie_cake_shop", "dessert_shop", "donut_shop"},
    "corner": {"convenience_store", "grocery_store", "supermarket", "liquor_store", "off_license", "food_and_beverage_store", "newsagent", "tobacco_shop"},
    "bookies": {"bookmaker", "betting_shop", "gaming_venue", "casino", "bingo_hall"},
    "hair": {"hair_salon", "barber", "beauty_salon", "nail_salon", "personal_or_beauty_service"},
    "tanning": {"tanning_salon"},
    "pharmacy": {"pharmacy", "pharmacy_and_drug_store", "drugstore"},
    "bank": {"bank", "bank_or_credit_union", "atm", "financial_service"},
    "charity": {"thrift_store", "second_hand_store", "charity_shop"},
    "fashion": {"clothing_store", "fashion_and_apparel_store", "shoe_store", "sporting_goods_store", "womens_clothing_store", "mens_clothing_store"},
    "phone": {"mobile_phone_store", "electronics_store", "computer_store"},
    "nightclub": {"dance_club", "night_club", "music_venue"},
    "hotel": {"hotel", "lodging", "hostel", "guest_house"},
    "gym": {"gym", "fitness_studio", "sport_or_fitness_facility"},
    "shop": {"discount_store", "gift_shop", "hardware_store", "hardware_home_and_garden_store", "books_music_and_video_store",
             "shopping", "specialty_store", "department_store", "variety_store", "flowers_and_gifts_store", "pet_store",
             "arts_crafts_and_hobby_store", "furniture_store", "toy_store", "jewelry_store"},
}
KIND_IDS = list(KINDS.keys())


def classify(primary, hierarchy, basic):
    keys = [primary or ""] + list(hierarchy or []) + [basic or ""]
    for k in keys:
        for kind, s in TAX.items():
            if k in s:
                return kind
    return None


def name_for(kind, seed):
    rng = random.Random(seed)
    return rng.choice(KINDS[kind][1])
