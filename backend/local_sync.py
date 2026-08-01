import os
import json
import datetime
import logging
import urllib.request
import time

# Setup Logging
logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(levelname)s - %(message)s')

# Manually load .env variables to ensure portability without python-dotenv dependency
env_path = os.path.join(os.path.dirname(__file__), '.env')
if os.path.exists(env_path):
    with open(env_path, 'r') as f:
        for line in f:
            if '=' in line and not line.strip().startswith('#'):
                key, val = line.strip().split('=', 1)
                os.environ[key.strip()] = val.strip().strip('"').strip("'")

# Ensure required packages are present
try:
    import oci
except ImportError:
    logging.error("OCI Python SDK is not installed. Run: pip install oci")
    exit(1)

try:
    from google import genai
    from google.genai import types
except ImportError:
    logging.error("Google GenAI SDK is not installed. Run: pip install google-genai")
    exit(1)

# Retrieve Config Parameters
GEMINI_KEY = os.environ.get("GEMINI_API_KEY")
BUCKET_NAME = "toronto_connect_bucket"
EVENTS_FILE_NAME = "gta_events.json"
REGISTRY_FILE_NAME = "gta_static_registry.json"

GEMINI_MODEL = "gemini-2.5-flash"

if not GEMINI_KEY:
    logging.error("GEMINI_API_KEY is not defined in backend/.env or environment variables.")
    exit(1)

# Initialize Gemini Client
gemini_client = genai.Client(
    api_key=GEMINI_KEY,
    http_options=types.HttpOptions(timeout=120000)
)

def fetch_live_events():
    """Discover real events across the GTA using Google Search grounding."""
    target_cities = [
        "Toronto", "Mississauga", "Brampton", "Vaughan", 
        "Markham", "Richmond Hill", "Oakville", "Burlington", 
        "Pickering", "Oshawa"
    ]
    cities_str = ", ".join(target_cities)
    current_date = datetime.date.today().strftime("%Y-%m-%d")

    prompt = f"""
    Search for actual upcoming public festivals, food events, concerts, professional sports games, and community gatherings in the Greater Toronto Area (GTA) cities: {cities_str}.
    Find events happening between {current_date} and the next 45 days.
    
    You must extract and structure the details for at least 15-20 distinct upcoming events.
    For local community events, prioritize and search extensively for events catering to specific cultural communities such as Bangladeshi, Indian, Chinese, Black, Filipino, Latin American, and Middle Eastern, while also including a general representation of other ethnic and general-audience community events.
    For each event, categorize it as either a local community event (scope: "community") or a major high-profile event like stadium concerts, pro sports matches, or major regional festivals (scope: "major").
    
    Format the output strictly as a JSON array of objects with the following schema:
    [
      {{
        "id": "unique-slug-or-id",
        "title": "Official Event Title",
        "description": "A concise description of the event. Remove markup or messy text.",
        "start_date": "YYYY-MM-DD",
        "end_date": "YYYY-MM-DD",
        "location_name": "Venue Name (e.g. Scotiabank Arena, Celebration Square)",
        "address": "Street address of the venue",
        "city": "City name (e.g., Toronto, Brampton, Mississauga)",
        "latitude": 43.6532, // float coordinate or null
        "longitude": -79.3832, // float coordinate or null
        "category": ["Food", "Cultural", "Music", "Arts", "Sports", "Family", "Other"], // Choose suitable tags
        "cost": "Free or estimated admission cost details",
        "url": "Official event website link",
        "scope": "community", // "community" or "major"
        "target_communities": ["South Asian", "Indian"] // List of target cultural, ethnic, or linguistic groups that this event specifically caters to or is organized by (e.g. ["South Asian", "Indian", "Bangladeshi"], ["East Asian", "Chinese"], ["Black"], ["Filipino"], ["Latin American"], ["Middle Eastern"], ["Italian"], ["Greek"], ["Caribbean"]). Default to ["General"] if general audience.
      }}
    ]

    Return ONLY the raw JSON array. Do not wrap it in markdown code fences (like ```json), and do not include extra conversational text.
    """

    logging.info("Querying Gemini with Google Search grounding for live GTA events...")
    try:
        response = gemini_client.models.generate_content(
            model=GEMINI_MODEL,
            contents=prompt,
            config=types.GenerateContentConfig(
                tools=[types.Tool(google_search=types.GoogleSearch())]
            )
        )
        text = response.text.strip()
        
        # Strip markdown wrapper if present
        if text.startswith("```"):
            lines = text.splitlines()
            if lines[0].startswith("```json") or lines[0].startswith("```"):
                text = "\n".join(lines[1:-1]) if lines[-1].startswith("```") else "\n".join(lines[1:])
        
        events = json.loads(text)
        logging.info(f"Retrieved {len(events)} events successfully.")
        return events
    except Exception as e:
        logging.error(f"Gemini event generation failed: {e}")
        return []

def merge_and_prune_events(existing_events, new_events):
    """Merge existing and new events by unique 'id' and prune events older than 90 days,
    while always preserving manual overrides."""
    merged = {e["id"]: e for e in existing_events}
    for e in new_events:
        eid = e["id"]
        if eid in merged and merged[eid].get("is_manual") is True:
            # Preserve manual override event
            continue
        merged[eid] = e
        
    today = datetime.date.today()
    three_months_ago = today - datetime.timedelta(days=90)
    
    active_and_history = []
    for e in merged.values():
        if e.get("is_manual") is True:
            active_and_history.append(e)
            continue
            
        end_date_str = e.get("end_date") or e.get("start_date")
        if end_date_str:
            try:
                end_date = datetime.datetime.strptime(end_date_str, "%Y-%m-%d").date()
                if end_date >= three_months_ago:
                    active_and_history.append(e)
            except ValueError:
                active_and_history.append(e)
        else:
            active_and_history.append(e)
            
    try:
        active_and_history.sort(key=lambda x: x.get("start_date", ""), reverse=True)
    except Exception:
        pass
        
    return active_and_history

def validate_url(url):
    """Pings the event URL. Returns the URL if HTTP status is 200/201/301/302, else returns 'null'."""
    if not url or url.lower() in ["null", "none", "n/a", ""]:
        return "null"
    
    url = url.strip()
    if not (url.startswith("http://") or url.startswith("https://")):
        return "null"
        
    try:
        req = urllib.request.Request(
            url, 
            headers={'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36'}
        )
        with urllib.request.urlopen(req, timeout=2.0) as response:
            status = response.status
            if status in [200, 201, 301, 302]:
                return url
            else:
                logging.warning(f"URL validation failed for {url} with status {status}")
                return "null"
    except Exception as e:
        logging.warning(f"URL check exception for {url}: {e}")
        return "null"

def check_coordinates(lat, lng):
    """Verify coordinates reside in the Greater Toronto Area (GTA) bounding box."""
    if lat is None or lng is None:
        return None, None
    try:
        lat = float(lat)
        lng = float(lng)
        # Bounding box for Greater Toronto Area (GTA)
        if 43.3 <= lat <= 44.3 and -80.2 <= lng <= -78.5:
            return lat, lng
        else:
            logging.warning(f"Coordinates outside GTA bounding box: ({lat}, {lng})")
            return None, None
    except (ValueError, TypeError):
        return None, None

def check_dates(start_date_str, end_date_str):
    """Verify event start and end dates make chronological sense and are in the future."""
    try:
        today = datetime.date.today()
        start_date = datetime.datetime.strptime(start_date_str, "%Y-%m-%d").date()
        end_date = datetime.datetime.strptime(end_date_str, "%Y-%m-%d").date()
        
        if end_date < start_date:
            logging.warning(f"Sanity check failed: end_date ({end_date}) is before start_date ({start_date})")
            return False
            
        if end_date < today:
            logging.warning(f"Sanity check failed: end_date ({end_date}) is in the past")
            return False
            
        return True
    except (ValueError, TypeError) as e:
        logging.warning(f"Date parsing error: {e}")
        return False

def double_llm_verification(events):
    """Call Gemini again with search grounding to review generated events and prune hallucinations."""
    if not events:
        return []
    
    validation_prompt = f"""
    You are a data validation checker. Review the following JSON array of events for accuracy and real-world scheduling status:
    {json.dumps(events, indent=2)}

    Use Google Search grounding to verify the listed events.
    For each event:
    1. Verify if the event is actually scheduled to happen on the stated dates.
    2. Remove any event that has been canceled, postponed, or is entirely hallucinated/made up.
    
    Return the updated JSON array with any invalid/hallucinated events removed.
    Return ONLY the raw JSON array. Do not wrap it in markdown fences, and do not include extra conversational text.
    """
    
    logging.info("Performing double LLM verification check...")
    try:
        response = gemini_client.models.generate_content(
            model=GEMINI_MODEL,
            contents=validation_prompt,
            config=types.GenerateContentConfig(
                tools=[types.Tool(google_search=types.GoogleSearch())]
            )
        )
        text = response.text.strip()
        
        if text.startswith("```"):
            lines = text.splitlines()
            if lines[0].startswith("```json") or lines[0].startswith("```"):
                text = "\n".join(lines[1:-1]) if lines[-1].startswith("```") else "\n".join(lines[1:])
        
        verified_events = json.loads(text)
        logging.info(f"Double LLM check completed. Before: {len(events)}, After: {len(verified_events)}")
        return verified_events
    except Exception as e:
        logging.error(f"Double LLM check failed: {e}. Falling back to original generated events list.")
        return events

def validate_and_clean_events(events):
    """Run all validation pipelines on the events list."""
    # 1. Run Double LLM Check
    verified_events = double_llm_verification(events)
    
    # 2. Run Sanity and Boundary Filters
    cleaned_events = []
    for e in verified_events:
        # Date Sanity check
        if not check_dates(e.get("start_date"), e.get("end_date")):
            continue
            
        # Coordinate Boundary check
        lat, lng = check_coordinates(e.get("latitude"), e.get("longitude"))
        e["latitude"] = lat
        e["longitude"] = lng
        
        # URL HTTP validation check
        e["url"] = validate_url(e.get("url"))
        
        cleaned_events.append(e)
        
    return cleaned_events

BASELINE_RELIGIOUS_LANDMARKS = [
    {
      "id": "islamic-foundation-toronto",
      "title": "Islamic Foundation of Toronto",
      "description": "One of the oldest and largest Islamic centers in Canada, featuring a beautiful large domed mosque. Serves daily prayers and holds large Friday (Jummah) congregations. Highly transit accessible.",
      "address": "441 Nugget Ave",
      "city": "Toronto",
      "latitude": 43.7992,
      "longitude": -79.2435,
      "category": "Explore",
      "cost": "Free",
      "sub_category": "Religious Landmarks",
      "rank": 30
    },
    {
      "id": "isna-canada-mosque",
      "title": "ISNA Canada Mosque",
      "description": "A prominent Islamic center in Mississauga offering complete prayer facilities, daily congregations, and community services. Highly welcoming to visitors.",
      "address": "2200 South Sheridan Way",
      "city": "Mississauga",
      "latitude": 43.5186,
      "longitude": -79.6582,
      "category": "Explore",
      "cost": "Free",
      "sub_category": "Religious Landmarks",
      "rank": 31
    },
    {
      "id": "jami-mosque-toronto",
      "title": "Jami Mosque Toronto",
      "description": "A historic mosque located in the west end of Toronto. Originally a church, it is historically the first mosque established in Toronto, offering five daily prayers.",
      "address": "56 Boustead Ave",
      "city": "Toronto",
      "latitude": 43.6473,
      "longitude": -79.4531,
      "category": "Explore",
      "cost": "Free",
      "sub_category": "Religious Landmarks",
      "rank": 32
    },
    {
      "id": "sayeda-khadija-centre",
      "title": "Sayeda Khadija Centre",
      "description": "A vibrant and welcoming Islamic center in Mississauga offering regular spiritual lectures, five daily prayers, and Friday Jummah services.",
      "address": "7150 Edwards Blvd",
      "city": "Mississauga",
      "latitude": 43.6450,
      "longitude": -79.6890,
      "category": "Explore",
      "cost": "Free",
      "sub_category": "Religious Landmarks",
      "rank": 33
    },
    {
      "id": "brampton-islamic-centre",
      "title": "Brampton Islamic Centre",
      "description": "A major mosque serving the Muslim community in Brampton, offering daily prayers, Islamic lectures, and Friday congregations.",
      "address": "65 Malta Ave",
      "city": "Brampton",
      "latitude": 43.6660,
      "longitude": -79.7288,
      "category": "Explore",
      "cost": "Free",
      "sub_category": "Religious Landmarks",
      "rank": 34
    },
    {
      "id": "jaffari-community-centre",
      "title": "Jaffari Community Centre",
      "description": "A massive, state-of-the-art Shia community center and mosque in Thornhill/Vaughan. Includes indoor recreation, library, and spacious prayer halls.",
      "address": "9000 Bathurst St",
      "city": "Vaughan",
      "latitude": 43.8340,
      "longitude": -79.4670,
      "category": "Explore",
      "cost": "Free",
      "sub_category": "Religious Landmarks",
      "rank": 35
    },
    {
      "id": "al-mahdi-islamic-centre",
      "title": "Al-Mahdi Islamic Centre",
      "description": "A local Islamic center in Pickering serving the Muslim community in the Durham region, offering regular prayers and congregation events.",
      "address": "2276 Brock Rd",
      "city": "Pickering",
      "latitude": 43.8745,
      "longitude": -79.0832,
      "category": "Explore",
      "cost": "Free",
      "sub_category": "Religious Landmarks",
      "rank": 36
    },
    {
      "id": "mosque-jame-abu-bakr-siddique",
      "title": "Jame Abu Bakr Siddique Masjid (SMA)",
      "description": "Scarborough Muslim Association's mosque, serving as a major religious, educational, and social hub. Offers daily prayers and large Friday congregations. Google Rating: 4.8★",
      "address": "2665 Lawrence Ave E",
      "city": "Toronto",
      "latitude": 43.7548,
      "longitude": -79.2665,
      "category": "Explore",
      "cost": "Free",
      "sub_category": "Religious Landmarks",
      "is_manual": True,
      "rank": 37
    }
]

BASELINE_STAYS = [
    {
      "id": "fairmont-royal-york",
      "title": "Fairmont Royal York",
      "description": "A legendary, landmark luxury hotel located directly opposite Union Station. Directly connected to the indoor PATH network and Union Station transit hub. Google Rating: 4.5★",
      "address": "100 Front St W",
      "city": "Toronto",
      "latitude": 43.6457,
      "longitude": -79.3815,
      "category": "Stay",
      "cost": "$350",
      "sub_category": "Premium"
    },
    {
      "id": "ritz-carlton-toronto",
      "title": "The Ritz-Carlton Toronto",
      "description": "Luxury hotel overlooking Lake Ontario, featuring a premium Spa My Blend by Clarins, an indoor saltwater pool, and Italian dining. Google Rating: 4.6★",
      "address": "181 Wellington St W",
      "city": "Toronto",
      "latitude": 43.6450,
      "longitude": -79.3870,
      "category": "Stay",
      "cost": "$550",
      "sub_category": "Premium"
    },
    {
      "id": "pickering-casino-resort",
      "title": "Pickering Casino Resort Hotel",
      "description": "Premium modern casino resort featuring a heated indoor pool, live concert theatre, multiple dining outlets, and gaming. Google Rating: 4.2★",
      "address": "888 Durham Live Ave",
      "city": "Pickering",
      "latitude": 43.8290,
      "longitude": -79.0340,
      "category": "Stay",
      "cost": "$220",
      "sub_category": "Premium"
    },
    {
      "id": "four-seasons-toronto",
      "title": "Four Seasons Hotel Toronto",
      "description": "Sophisticated luxury hotel in Yorkville featuring an indoor swimming pool, a full-service spa, and French dining by Daniel Boulud. Google Rating: 4.7★",
      "address": "60 Yorkville Ave",
      "city": "Toronto",
      "latitude": 43.6721,
      "longitude": -79.3904,
      "category": "Stay",
      "cost": "$650",
      "sub_category": "Premium"
    },
    {
      "id": "chelsea-hotel",
      "title": "Chelsea Hotel Toronto",
      "description": "Spacious family hotel in the heart of downtown Toronto featuring a heated indoor family pool with a corkscrew water slide. Google Rating: 4.0★",
      "address": "33 Gerrard St W",
      "city": "Toronto",
      "latitude": 43.6591,
      "longitude": -79.3831,
      "category": "Stay",
      "cost": "$190",
      "sub_category": "Moderate"
    },
    {
      "id": "sheraton-gateway-yyz",
      "title": "Sheraton Gateway YYZ",
      "description": "Premium airport hotel directly connected to YYZ Terminal 3 via climate-controlled walkway, featuring an indoor pool and fitness centre. Google Rating: 4.2★",
      "address": "Toronto Pearson International Airport Terminal 3",
      "city": "Mississauga",
      "latitude": 43.6818,
      "longitude": -79.6125,
      "category": "Stay",
      "cost": "$280",
      "sub_category": "Moderate"
    },
    {
      "id": "aloft-vaughan-mills",
      "title": "Aloft Vaughan Mills",
      "description": "Modern trendy hotel featuring a lively Re:mix lounge, indoor pool, and quick access to Vaughan Mills shopping mall. Google Rating: 4.2★",
      "address": "151 Bass Pro Mills Dr",
      "city": "Vaughan",
      "latitude": 43.7960,
      "longitude": -79.5385,
      "category": "Stay",
      "cost": "$180",
      "sub_category": "Moderate"
    },
    {
      "id": "waterfront-hotel-burlington",
      "title": "Waterfront Hotel Downtown Burlington",
      "description": "Chic modern hotel situated directly on Lake Ontario shores in Spencer Smith Park, overlooking the Burlington Pier. Google Rating: 4.2★",
      "address": "2020 Lakeshore Rd",
      "city": "Burlington",
      "latitude": 43.3210,
      "longitude": -79.7980,
      "category": "Stay",
      "cost": "$195",
      "sub_category": "Moderate"
    },
    {
      "id": "hilton-garden-inn-brampton",
      "title": "Hilton Garden Inn Toronto/Brampton",
      "description": "Featuring modern rooms, an indoor pool, on-site restaurant, and proximity to Brampton's corporate parks. Google Rating: 4.1★",
      "address": "2648 Steeles Ave E",
      "city": "Brampton",
      "latitude": 43.7381,
      "longitude": -79.6974,
      "category": "Stay",
      "cost": "$170",
      "sub_category": "Moderate"
    },
    {
      "id": "hi-toronto-hostel",
      "title": "HI Toronto Hostel",
      "description": "A highly social budget option offering shared dorm rooms and guided city walks in downtown Toronto. Google Rating: 4.0★",
      "address": "76 Church St",
      "city": "Toronto",
      "latitude": 43.6502,
      "longitude": -79.3745,
      "category": "Stay",
      "cost": "$65",
      "sub_category": "Budget"
    },
    {
      "id": "super-8-brampton",
      "title": "Super 8 by Wyndham Brampton",
      "description": "Simple budget motel offering free breakfast, pool access, and quick transit links to central GTA highways. Google Rating: 3.8★",
      "address": "30 Clark Blvd",
      "city": "Brampton",
      "latitude": 43.6930,
      "longitude": -79.7280,
      "category": "Stay",
      "cost": "$115",
      "sub_category": "Budget"
    },
    {
      "id": "days-inn-toronto-east-lakeview",
      "title": "Days Inn by Wyndham Toronto East Lakeview",
      "description": "Convenient budget motel offering free parking, breakfast, and easy access to Toronto's lakefront boardwalk. Google Rating: 3.7★",
      "address": "2151 Kingston Rd",
      "city": "Toronto",
      "latitude": 43.6982,
      "longitude": -79.2554,
      "category": "Stay",
      "cost": "$110",
      "sub_category": "Budget"
    },
    {
      "id": "monte-carlo-inn-airport-suites",
      "title": "Monte Carlo Inn Airport Suites",
      "description": "Affordable comfort suites near YYZ Pearson Airport, offering complimentary breakfast and airport shuttles. Google Rating: 3.9★",
      "address": "7035 Edwards Blvd",
      "city": "Mississauga",
      "latitude": 43.6492,
      "longitude": -79.6890,
      "category": "Stay",
      "cost": "$125",
      "sub_category": "Budget"
    }
]

def fetch_live_stays():
    """Discover real hotels, resorts, and hostels across the GTA using Google Search grounding."""
    target_cities = [
        "Toronto", "Mississauga", "Brampton", "Vaughan", 
        "Burlington", "Pickering"
    ]
    cities_str = ", ".join(target_cities)
    prompt = f"""
    Search for actual highly-rated accommodations (hotels, boutique resorts, and hostels) in the Greater Toronto Area (GTA) cities: {cities_str}.
    Find real places currently open for bookings.
    
    You must extract and structure the details for at least 8-12 distinct accommodations.
    For each accommodation, determine:
    1. Its price tier category: "Premium" (estimated >$300/night), "Moderate" ($130-$300/night), or "Budget" (<$130/night).
    2. Its estimated room cost per night (e.g. "$320", "$160", "$75").
    3. Its exact street address, city, and correct latitude/longitude coordinates (as floats, not strings).
    4. A concise description of the hotel, key amenities (like pools, spas, PATH/airport connections), and highlights.
    
    Format the output strictly as a JSON array of objects with the following schema:
    [
      {{
        "id": "unique-slug-or-id",
        "title": "Official Hotel/Hostel Name",
        "description": "A concise description of the stay, key amenities, and highlights. Remove HTML/markdown.",
        "address": "Street address of the stay",
        "city": "City name (e.g., Toronto, Mississauga, Brampton, Vaughan, Burlington, Pickering)",
        "latitude": 43.6457,
        "longitude": -79.3815,
        "category": "Stay",
        "cost": "$320",
        "sub_category": "Premium"
      }}
    ]
    
    Return ONLY the raw JSON array. Do not wrap it in markdown code fences, and do not include extra conversational text.
    """
    logging.info("Querying Gemini with Google Search grounding for live GTA stays...")
    try:
        response = gemini_client.models.generate_content(
            model=GEMINI_MODEL,
            contents=prompt,
            config=types.GenerateContentConfig(
                tools=[types.Tool(google_search=types.GoogleSearch())]
            )
        )
        text = response.text.strip()
        if text.startswith("```"):
            lines = text.splitlines()
            if lines[0].startswith("```json") or lines[0].startswith("```"):
                text = "\n".join(lines[1:-1]) if lines[-1].startswith("```") else "\n".join(lines[1:])
        
        stays = json.loads(text)
        valid_stays = []
        for s in stays:
            if not all(k in s for k in ("id", "title", "description", "address", "city", "latitude", "longitude", "category", "cost", "sub_category")):
                continue
            s["category"] = "Stay"
            if s["sub_category"] not in ("Premium", "Moderate", "Budget"):
                cost_str = s["cost"].replace("$", "").strip()
                try:
                    cost_val = float(cost_str)
                    if cost_val > 300:
                        s["sub_category"] = "Premium"
                    elif cost_val >= 130:
                        s["sub_category"] = "Moderate"
                    else:
                        s["sub_category"] = "Budget"
                except:
                    s["sub_category"] = "Moderate"
            valid_stays.append(s)
            
        logging.info(f"Retrieved {len(valid_stays)} stays successfully from Gemini.")
        return valid_stays
    except Exception as e:
        logging.error(f"Gemini stay generation failed: {e}")
        return []

def merge_registry_items(baseline, existing, dynamic=None):
    """Merges baseline items, existing OCI items, and newly crawled dynamic items,
    prioritizing manual override items (where 'is_manual' is True) and baseline updates."""
    merged = []
    seen_ids = set()
    
    # 1. First, preserve any manual overrides from the existing OCI file
    if existing:
        for item in existing:
            if item.get("is_manual") is True:
                merged.append(item)
                seen_ids.add(item["id"])
                
    # 2. Next, add baseline items (if they weren't already added as manual overrides)
    for item in baseline:
        if item["id"] not in seen_ids:
            existing_match = next((x for x in existing if x["id"] == item["id"]), None) if existing else None
            if existing_match:
                # Merge existing details but keep it as non-manual unless user specified
                merged_item = {**existing_match, **item}
                if existing_match.get("is_manual"):
                    merged_item["is_manual"] = True
                merged.append(merged_item)
            else:
                merged.append(item)
            seen_ids.add(item["id"])
            
    # 3. Next, add any other existing non-manual items that might have been uploaded previously
    if existing:
        for item in existing:
            if item["id"] not in seen_ids:
                merged.append(item)
                seen_ids.add(item["id"])
                
    # 4. Finally, add newly crawled dynamic items (if provided)
    if dynamic:
        for item in dynamic:
            if item["id"] not in seen_ids:
                title_lower = item["title"].lower().strip()
                duplicate = False
                for m in merged:
                    if m["title"].lower().strip() == title_lower:
                        duplicate = True
                        break
                if not duplicate:
                    merged.append(item)
                    seen_ids.add(item["id"])
                    
    return merged

def fetch_live_trip_plans(weather_tone):
    """Discover and generate 1-day, 3-day, and 7-day trip plans across major starting cities,
    optimized for either warm (summer) or cold (winter/rainy) weather conditions using Gemini with Search grounding."""
    target_cities = ["Toronto", "Mississauga", "Brampton", "Vaughan", "Burlington", "Oshawa"]
    cities_str = ", ".join(target_cities)
    
    desc_opt = "sunny, warm summer weather (focusing on outdoor walking tours, beaches, waterfront parks, gardens, and open-air patios)" if weather_tone == "warm" else "cold winter, snowy, or heavy rainy weather (focusing on indoor galleries, science centers, shopping malls, PATH systems, and indoor entertainment)"

    prompt = f"""
    Create custom 1-Day, 3-Day, and 7-Day travel itineraries starting from different hub cities in the Greater Toronto Area (GTA).
    The starting hub cities are: {cities_str}.
    
    You MUST generate the "{weather_tone}" version of the itineraries for each starting city and duration.
    The itineraries must be highly optimized for {desc_opt}.
    
    Structure the result strictly as a JSON array of objects:
    [
      {{
        "id": "trip-{{1day/3day/7day}}-{{city_name_lowercase}}-{weather_tone}",
        "title": "{{1-Day / 3-Day / 7-Day}} Itinerary starting from {{City}}",
        "description": "Day-by-day plan with concrete times and specific spots. Format with clean newlines (\\\\n) and bullet points. Mention transit notes where appropriate.",
        "address": "Starting Hub (e.g. Union Station, Square One Terminal, Brampton GO)",
        "city": "{{Toronto/Mississauga/Brampton/Vaughan/Burlington/Oshawa}}",
        "latitude": 43.6532,
        "longitude": -79.3832,
        "category": "Explore",
        "cost": "Estimated admission or transportation cost",
        "sub_category": "{{Day Trips / 3-Day Trips / 7-Day Trips}}"
      }}
    ]
    
    You must ensure that:
    - The itineraries are realistic, with transit-friendly local routing.
    - CRITICAL: Verify using Google Search that none of the recommended spots, restaurants, or hotels are permanently closed, temporarily closed, or currently shut down (e.g., do NOT include the Ontario Science Centre as it is permanently closed). Only recommend actively operating attractions.
    - CRITICAL: Every 3-Day and 7-Day itinerary, regardless of the starting city, MUST include a planned trip to Niagara Falls.
    - For 7-Day itineraries, do NOT restrict plans strictly to the GTA boundaries; include excursions to nearby regions (e.g., Niagara, Muskoka lakes, Blue Mountain resorts, Bruce Peninsula).
    - Prioritize highly-rated iconic destinations like the CN Tower, Ripley's Aquarium of Canada, Royal Ontario Museum, Art Gallery of Ontario, and Toronto Islands.
    - Toronto itineraries utilize the PATH and TTC Subway for the cold version, and Toronto Islands/Harbourfront/Beaches for the warm version.
    - Vaughan itineraries include Wonderland/Kortright for warm, and Vaughan Mills/LEGOLAND/indoor parks for cold.
    - Burlington/Mississauga/Brampton/Oshawa itineraries highlight regional local highlights (e.g., Royal Botanical Gardens for Burlington, Square One/Celebration Square for Mississauga, Gage Park for Brampton, Parkwood Estate for Oshawa).
    
    Return ONLY the raw JSON array. Do not wrap it in markdown fences, and do not include extra chat text.
    """
    
    logging.info(f"Querying Gemini with Google Search grounding for dynamic GTA {weather_tone} trip plans...")
    try:
        response = gemini_client.models.generate_content(
            model=GEMINI_MODEL,
            contents=prompt,
            config=types.GenerateContentConfig(
                tools=[types.Tool(google_search=types.GoogleSearch())]
            )
        )
        text = response.text.strip()
        if text.startswith("```"):
            lines = text.splitlines()
            if lines[0].startswith("```json") or lines[0].startswith("```"):
                text = "\n".join(lines[1:-1]) if lines[-1].startswith("```") else "\n".join(lines[1:])
        
        trip_plans = json.loads(text)
        valid_plans = []
        for p in trip_plans:
            if not all(k in p for k in ("id", "title", "description", "address", "city", "latitude", "longitude", "category", "cost", "sub_category")):
                continue
            p["category"] = "Explore"
            id_lower = p["id"].lower()
            if "1day" in id_lower or "1-day" in id_lower:
                p["sub_category"] = "Day Trips"
            elif "3day" in id_lower or "3-day" in id_lower:
                p["sub_category"] = "3-Day Trips"
            elif "7day" in id_lower or "7-day" in id_lower:
                p["sub_category"] = "7-Day Trips"
            
            valid_plans.append(p)
            
        logging.info(f"Retrieved {len(valid_plans)} {weather_tone} trip plans successfully from Gemini.")
        return valid_plans
    except Exception as e:
        logging.error(f"Gemini {weather_tone} trip plans generation failed: {e}")
        return []

def fetch_live_religious_landmarks():
    """Discover prominent mosques, Islamic community centers, and prayer spaces across major GTA cities using Gemini with Search grounding."""
    prompt = """
    Identify prominent mosques, Islamic community centers, and active public prayer locations across the Greater Toronto Area (GTA) cities: Toronto, Mississauga, Brampton, Vaughan, Burlington, Pickering, and Oshawa.
    Focus on places that serve daily congregations and Friday (Jummah) prayers.
    
    Structure the result strictly as a JSON array of objects:
    [
      {
        "id": "mosque-{name_lowercase_slug}",
        "title": "Name of the Mosque / Center",
        "description": "Brief description highlighting facilities, prayer halls, congregation notes, transit accessibility, and community welcome.",
        "address": "Street Address",
        "city": "City Name (e.g. Toronto, Mississauga, Brampton, Vaughan, Burlington, Pickering, Oshawa)",
        "latitude": 43.6532,
        "longitude": -79.3832,
        "category": "Explore",
        "cost": "Free",
        "sub_category": "Religious Landmarks"
      }
    ]
    
    Return ONLY the raw JSON array. Do not wrap it in markdown fences, and do not include extra chat text.
    """
    
    logging.info("Querying Gemini with Google Search grounding for live GTA mosques...")
    try:
        response = gemini_client.models.generate_content(
            model=GEMINI_MODEL,
            contents=prompt,
            config=types.GenerateContentConfig(
                tools=[types.Tool(google_search=types.GoogleSearch())]
            )
        )
        text = response.text.strip()
        if text.startswith("```"):
            lines = text.splitlines()
            if lines[0].startswith("```json") or lines[0].startswith("```"):
                text = "\n".join(lines[1:-1]) if lines[-1].startswith("```") else "\n".join(lines[1:])
        
        mosques = json.loads(text)
        valid_mosques = []
        for m in mosques:
            if not all(k in m for k in ("id", "title", "description", "address", "city", "latitude", "longitude")):
                continue
            m["category"] = "Explore"
            m["sub_category"] = "Religious Landmarks"
            m["cost"] = "Free"
            valid_mosques.append(m)
            
        logging.info(f"Retrieved {len(valid_mosques)} mosques successfully from Gemini.")
        return valid_mosques
    except Exception as e:
        logging.error(f"Gemini mosques generation failed: {e}")
        return []

def merge_religious_landmarks(baseline, dynamic):
    """Combines baseline mosques with dynamically crawled mosques without duplicates."""
    seen_ids = set()
    seen_titles = set()
    merged = []
    
    for m in baseline:
        merged.append(m)
        seen_ids.add(m["id"])
        seen_titles.add(m["title"].lower().strip())
        
    for m in dynamic:
        slug = m["id"]
        title_lower = m["title"].lower().strip()
        if slug not in seen_ids and title_lower not in seen_titles:
            merged.append(m)
            seen_ids.add(slug)
            seen_titles.add(title_lower)
            
    return merged

def get_static_registry_data(stays):
    """Generates the researched GTA static tourist registry data (Explore, Food, Stay)."""
    return {
      "explore": [
        {
          "id": "niagara-falls",
          "title": "Niagara Falls & Clifton Hill",
          "description": "Canada's most iconic natural wonder. Marvel at the breathtaking Horseshoe Falls and explore the vibrant Clifton Hill district.",
          "address": "6650 Niagara River Pkwy",
          "city": "Niagara Falls",
          "latitude": 43.0896,
          "longitude": -79.0849,
          "category": "Explore",
          "cost": "Free (Viewing)",
          "sub_category": "Landmarks",
          "rank": 1
        },
        {
          "id": "cn-tower",
          "title": "CN Tower",
          "description": "Defining the Toronto skyline, the 553m CN Tower is Canada's premier landmark offering sweeping glass floors and lookouts.",
          "address": "290 Bremner Blvd",
          "city": "Toronto",
          "latitude": 43.6426,
          "longitude": -79.3871,
          "category": "Explore",
          "cost": "$45",
          "sub_category": "Landmarks",
          "rank": 2
        },
        {
          "id": "ripleys-aquarium",
          "title": "Ripley's Aquarium of Canada",
          "description": "Walk through underwater viewing tunnels featuring sharks, sawfish, jellyfish, and interactive touch tanks.",
          "address": "288 Bremner Blvd",
          "city": "Toronto",
          "latitude": 43.6421,
          "longitude": -79.3863,
          "category": "Explore",
          "cost": "$44",
          "sub_category": "Landmarks",
          "rank": 3
        },
        {
          "id": "casa-loma",
          "title": "Casa Loma Castle",
          "description": "Explore Toronto's majestic gothic revival castle, featuring 98 rooms, secret passages, towers, and beautiful estate gardens.",
          "address": "1 Austin Terrace",
          "city": "Toronto",
          "latitude": 43.6780,
          "longitude": -79.4094,
          "category": "Explore",
          "cost": "$40",
          "sub_category": "Landmarks",
          "rank": 4
        },
        {
          "id": "distillery-district",
          "title": "The Distillery Historic District",
          "description": "A charming pedestrian-only village featuring the largest collection of Victorian-era industrial architecture, art galleries, and cafes.",
          "address": "55 Mill St",
          "city": "Toronto",
          "latitude": 43.6503,
          "longitude": -79.3596,
          "category": "Explore",
          "cost": "Free",
          "sub_category": "Landmarks",
          "rank": 5
        },
        {
          "id": "royal-ontario-museum",
          "title": "Royal Ontario Museum (ROM)",
          "description": "Canada's largest museum showcasing art, culture, and natural history, wrapped in the iconic futuristic 'Michael Lee-Chin Crystal' architecture.",
          "address": "100 Queens Park",
          "city": "Toronto",
          "latitude": 43.6677,
          "longitude": -79.3948,
          "category": "Explore",
          "cost": "$23",
          "sub_category": "Landmarks",
          "rank": 6
        },
        {
          "id": "aga-khan-museum",
          "title": "Aga Khan Museum",
          "description": "A masterpiece of modern architecture hosting Islamic art and culture, set within serene parklands and reflecting pools.",
          "address": "77 Wynford Dr",
          "city": "Toronto",
          "latitude": 43.7250,
          "longitude": -79.3320,
          "category": "Explore",
          "cost": "$20",
          "sub_category": "Landmarks",
          "rank": 7
        },
        {
          "id": "art-gallery-of-ontario",
          "title": "Art Gallery of Ontario (AGO)",
          "description": "One of North America's most distinguished art museums, featuring a stunning wood-and-glass facade designed by Frank Gehry.",
          "address": "317 Dundas St W",
          "city": "Toronto",
          "latitude": 43.6536,
          "longitude": -79.3925,
          "category": "Explore",
          "cost": "$30",
          "sub_category": "Landmarks",
          "rank": 8
        },
        {
          "id": "toronto-zoo",
          "title": "Toronto Zoo",
          "description": "Explore Canada's largest zoo, spanning 710 acres in Scarborough with over 5,000 animals grouped by geographic regions.",
          "address": "2000 Meadowvale Rd",
          "city": "Toronto",
          "latitude": 43.8201,
          "longitude": -79.1829,
          "category": "Explore",
          "cost": "$29",
          "sub_category": "Landmarks",
          "rank": 9
        },
        {
          "id": "mississauga-square",
          "title": "Celebration Square",
          "description": "Mississauga's premier public plaza hosting massive community cultural food festivals, concerts, and winter ice skating.",
          "address": "300 City Centre Dr",
          "city": "Mississauga",
          "latitude": 43.5886,
          "longitude": -79.6444,
          "category": "Explore",
          "cost": "Free",
          "sub_category": "Landmarks",
          "rank": 10
        },
        {
          "id": "thermea-spa-whitby",
          "title": "Thermea Spa Village",
          "description": "Massive outdoor Scandinavian thermotherapy wellness village featuring thermal baths, saunas, and massage pavilions in Whitby.",
          "address": "4015 Cochrane St",
          "city": "Whitby",
          "latitude": 43.9100,
          "longitude": -78.9600,
          "category": "Explore",
          "cost": "$115",
          "sub_category": "Landmarks",
          "rank": 11
        },
        {
          "id": "parkwood-estate-oshawa",
          "title": "Parkwood Estate National Historic Site",
          "description": "Stunning 55-room heritage grand mansion and architectural formal gardens of auto entrepreneur RS McLaughlin in Oshawa.",
          "address": "270 Simcoe St N",
          "city": "Oshawa",
          "latitude": 43.9030,
          "longitude": -78.8680,
          "category": "Explore",
          "cost": "$15",
          "sub_category": "Landmarks",
          "rank": 12
        },
        {
          "id": "canada-wonderland",
          "title": "Canada's Wonderland Day Trip",
          "description": "Canada's premier theme park featuring massive coasters like Leviathan, Yukon Striker, and a large water park in Vaughan.",
          "address": "1 Canada's Wonderland Dr",
          "city": "Vaughan",
          "latitude": 43.8430,
          "longitude": -79.5390,
          "category": "Explore",
          "cost": "$54",
          "sub_category": "Day Trips",
          "rank": 13
        },
        {
          "id": "toronto-islands-ferry",
          "title": "Toronto Islands Day Trip",
          "description": "Take a short ferry ride to a car-free island paradise featuring sandy beaches, bike rentals, and boardwalks.",
          "address": "9 Queens Quay West",
          "city": "Toronto",
          "latitude": 43.6401,
          "longitude": -79.3780,
          "category": "Explore",
          "cost": "$9 ferry",
          "sub_category": "Day Trips",
          "rank": 14
        },
        {
          "id": "pickering-museum-village",
          "title": "Pickering Museum Day Trip",
          "description": "Step back in time at this living history museum featuring 19 heritage buildings, gardens, and blacksmith shops.",
          "address": "2365 Concession Road 6",
          "city": "Pickering",
          "latitude": 43.9160,
          "longitude": -79.0720,
          "category": "Explore",
          "cost": "$10",
          "sub_category": "Day Trips",
          "rank": 15
        },
        {
          "id": "caledon-badlands-drive",
          "title": "Caledon Badlands 3-Day Trip",
          "description": "Explore the spectacular exposed red-shale hills of Caledon, combined with local farmers markets and hiking trails.",
          "address": "1739 Olde Base Line Rd",
          "city": "Caledon",
          "latitude": 43.7580,
          "longitude": -79.9400,
          "category": "Explore",
          "cost": "Free",
          "sub_category": "3-Day Trips",
          "rank": 16
        },
        {
          "id": "niagara-escarpment-tour",
          "title": "Niagara Escarpment 7-Day Road Trip",
          "description": "Grand scenic tour spanning the GTA boundaries, showcasing local wineries, conservation forests, and historic mills.",
          "address": "Halton Hills Drive",
          "city": "Halton Hills",
          "latitude": 43.6300,
          "longitude": -79.9000,
          "category": "Explore",
          "cost": "Free access",
          "sub_category": "7-Day Trips",
          "rank": 17
        },
        {
          "id": "scarborough-bluffs",
          "title": "Scarborough Bluffs Park",
          "description": "Scenic white geological cliffs stretching 15km along the waterfront, offering beach hikes and parks.",
          "address": "1 Bluffers Park Rd",
          "city": "Toronto",
          "latitude": 43.7032,
          "longitude": -79.2274,
          "category": "Explore",
          "cost": "Free",
          "sub_category": "Nature Trails",
          "rank": 18
        },
        {
          "id": "port-credit-lighthouse",
          "title": "Port Credit Harbor & Lighthouse",
          "description": "Beautiful waterfront harbor walk featuring boutiques, cafes, and scenic marina lookouts in Mississauga.",
          "address": "105 Lakeshore Rd W",
          "city": "Mississauga",
          "latitude": 43.5515,
          "longitude": -79.5855,
          "category": "Explore",
          "cost": "Free",
          "sub_category": "Nature Trails",
          "rank": 19
        },
        {
          "id": "milne-dam-park",
          "title": "Milne Dam Conservation Park",
          "description": "Huge park in Markham containing wetlands, picnic sites, suspension bridge, and forest birdwatching trails.",
          "address": "8251 McCowan Rd",
          "city": "Markham",
          "latitude": 43.8640,
          "longitude": -79.2780,
          "category": "Explore",
          "cost": "Free",
          "sub_category": "Nature Trails",
          "rank": 20
        },
        {
          "id": "frenchmans-bay-pickering",
          "title": "Frenchman's Bay Waterfront",
          "description": "Nautical village harbor in Pickering featuring boardwalk strolls, yacht club vistas, beaches, and local shops.",
          "address": "505 Liverpool Rd",
          "city": "Pickering",
          "latitude": 43.8150,
          "longitude": -79.0820,
          "category": "Explore",
          "cost": "Free",
          "sub_category": "Nature Trails",
          "rank": 21
        },
        {
          "id": "lakeview-park-oshawa",
          "title": "Lakeview Park & Beach",
          "description": "Beautiful mature waterfront park in Oshawa featuring sand beaches, historical museums, and connections to the Waterfront Trail.",
          "address": "55 Lakeview Park Ave",
          "city": "Oshawa",
          "latitude": 43.8580,
          "longitude": -78.8250,
          "category": "Explore",
          "cost": "Free",
          "sub_category": "Nature Trails",
          "rank": 22
        },
        {
          "id": "high-park-toronto",
          "title": "High Park Trails & Gardens",
          "description": "Toronto's premier municipal park featuring beautiful cherry blossom walks, nature trails, Grenadier Pond, and a zoo.",
          "address": "1873 Bloor St W",
          "city": "Toronto",
          "latitude": 43.6468,
          "longitude": -79.4629,
          "category": "Explore",
          "cost": "Free",
          "sub_category": "Nature Trails",
          "rank": 23
        }
      ],
      "food": [
        {
          "id": "tandoori-flame",
          "title": "Tandoori Flame",
          "description": "North America's largest Indian buffet, located in Brampton, showcasing multiple live tandoor stations and 150+ items. Google Rating: 4.1★",
          "address": "8150 Dixie Rd",
          "city": "Brampton",
          "latitude": 43.6841,
          "longitude": -79.6974,
          "category": "Food",
          "cost": "$30",
          "sub_category": "South Asian"
        },
        {
          "id": "guru-lukshmi",
          "title": "Guru Lukshmi",
          "description": "Renowned Mississauga spot serving exceptionally crispy, traditional South Indian dosas, idlis, and sambar. Google Rating: 4.6★",
          "address": "7070 Saint Barbara Blvd",
          "city": "Mississauga",
          "latitude": 43.6582,
          "longitude": -79.7210,
          "category": "Food",
          "cost": "$15",
          "sub_category": "South Asian"
        },
        {
          "id": "lahore-tikka-house",
          "title": "Lahore Tikka House",
          "description": "A bustling East-end cultural landmark serving authentic tandoori sizzlers, seekh kababs, and traditional kulfi. Google Rating: 4.0★",
          "address": "1365 Gerrard St E",
          "city": "Toronto",
          "latitude": 43.6720,
          "longitude": -79.3225,
          "category": "Food",
          "cost": "$22",
          "sub_category": "South Asian"
        },
        {
          "id": "karahi-point-finch",
          "title": "Karahi Point",
          "description": "Renowned for its Lahore-style sizzling chicken and goat karahis cooked in fresh ginger, garlic, and spices. Google Rating: 4.3★",
          "address": "2201 Finch Ave W",
          "city": "Toronto",
          "latitude": 43.7542,
          "longitude": -79.5447,
          "category": "Food",
          "cost": "$22",
          "sub_category": "South Asian"
        },
        {
          "id": "ghoroaa-prime",
          "title": "Ghoroaa Prime Restaurant",
          "description": "Legendary Danforth venue serving authentic Bangladeshi kacchi biryani, bhuna khichuri, and traditional fish curries. Google Rating: 4.2★",
          "address": "3010 Danforth Ave",
          "city": "Toronto",
          "latitude": 43.6908,
          "longitude": -79.2882,
          "category": "Food",
          "cost": "$15",
          "sub_category": "Bangladeshi"
        },
        {
          "id": "premium-sweets-scarborough",
          "title": "Premium Sweets & Restaurant",
          "description": "Famous upscale Bangladeshi dining spot serving authentic regional curries, singaras, and premium traditional mishti (sweets). Google Rating: 4.1★",
          "address": "1961 Lawrence Ave E",
          "city": "Toronto",
          "latitude": 43.7431,
          "longitude": -79.2942,
          "category": "Food",
          "cost": "$20",
          "sub_category": "Bangladeshi"
        },
        {
          "id": "sultans-dine-danforth",
          "title": "Sultans Dine",
          "description": "Renowned Bangladeshi venue famous for its rich and aromatic mutton kacchi biryani, chicken roast, and traditional borhani. Google Rating: 4.1★",
          "address": "2962 Danforth Ave",
          "city": "Toronto",
          "latitude": 43.6902,
          "longitude": -79.2908,
          "category": "Food",
          "cost": "$16",
          "sub_category": "Bangladeshi"
        },
        {
          "id": "pai-thai-toronto",
          "title": "Pai Northern Thai Kitchen",
          "description": "Award-winning, incredibly popular downtown restaurant serving authentic Northern Thai curries, pad thai, and street food. Google Rating: 4.6★",
          "address": "18 Duncan St",
          "city": "Toronto",
          "latitude": 43.6479,
          "longitude": -79.3887,
          "category": "Food",
          "cost": "$25",
          "sub_category": "East Asian"
        },
        {
          "id": "congee-queen-markham",
          "title": "Congee Queen",
          "description": "Popular spot serving premium Chinese congee, Cantonese noodles, duck dishes, and spicy General Tao chicken. Google Rating: 4.3★",
          "address": "2900 Steeles Ave E",
          "city": "Markham",
          "latitude": 43.8120,
          "longitude": -79.3520,
          "category": "Food",
          "cost": "$18",
          "sub_category": "East Asian"
        },
        {
          "id": "spoon-and-fork",
          "title": "Spoon & Fork",
          "description": "Vibrant all-you-can-taste Japanese sushi, dim sum, and Thai cuisine featuring digital ordering tables in Vaughan. Google Rating: 4.2★",
          "address": "1300 Portage Pkwy",
          "city": "Vaughan",
          "latitude": 43.7932,
          "longitude": -79.5290,
          "category": "Food",
          "cost": "$38",
          "sub_category": "East Asian"
        },
        {
          "id": "sansotei-ramen-dundas",
          "title": "Sansotei Ramen",
          "description": "Exceptionally popular Japanese noodle house famous for its rich, creamy tonkotsu pork bone broth and fresh thick ramen noodles. Google Rating: 4.5★",
          "address": "179 Dundas St W",
          "city": "Toronto",
          "latitude": 43.6548,
          "longitude": -79.3858,
          "category": "Food",
          "cost": "$16",
          "sub_category": "East Asian"
        },
        {
          "id": "paramount-mississauga",
          "title": "Paramount Fine Foods",
          "description": "Popular Halal venue serving freshly baked pita bread, chicken shawarma wraps, and traditional Middle Eastern charcoal grills. Google Rating: 4.1★",
          "address": "1290 Eglinton Ave E",
          "city": "Mississauga",
          "latitude": 43.6210,
          "longitude": -79.6540,
          "category": "Food",
          "cost": "$20",
          "sub_category": "Halal District"
        },
        {
          "id": "tabule-midtown",
          "title": "Tabule Lebanese Restaurant",
          "description": "Highly rated, chic restaurant serving premium Halal-friendly Lebanese cuisine, outstanding hummus, and skewered meats. Google Rating: 4.6★",
          "address": "2009 Yonge St",
          "city": "Toronto",
          "latitude": 43.6997,
          "longitude": -79.3973,
          "category": "Food",
          "cost": "$25",
          "sub_category": "Halal District"
        },
        {
          "id": "roman-zaman-mississauga",
          "title": "Roman Zaman",
          "description": "Authentic Syrian restaurant featuring traditional Middle Eastern decor, famous for cherry kababs, mixed grills, and fresh hot bread. Google Rating: 4.3★",
          "address": "325 Central Pkwy W",
          "city": "Mississauga",
          "latitude": 43.5795,
          "longitude": -79.6455,
          "category": "Food",
          "cost": "$24",
          "sub_category": "Halal District"
        },
        {
          "id": "terroni-queen-west",
          "title": "Terroni Italian Restaurant",
          "description": "Iconic, bustling Queen West restaurant serving thin-crust Southern Italian wood-fired pizzas and fresh handmade pastas. Google Rating: 4.3★",
          "address": "720 Queen St W",
          "city": "Toronto",
          "latitude": 43.6462,
          "longitude": -79.4095,
          "category": "Food",
          "cost": "$30",
          "sub_category": "European"
        },
        {
          "id": "scaramouche-restaurant",
          "title": "Scaramouche upscale French/European",
          "description": "Sophisticated upscale French-European fine dining known for its outstanding coconut cream pie and panoramic skyline views. Google Rating: 4.7★",
          "address": "1 Benvenuto Pl",
          "city": "Toronto",
          "latitude": 43.6814,
          "longitude": -79.4005,
          "category": "Food",
          "cost": "$75",
          "sub_category": "European"
        },
        {
          "id": "gusto-101-toronto",
          "title": "Gusto 101",
          "description": "Trendy Southern Italian trattoria serving freshly tossed pasta, wood-fired pizza, and house wines on a retractable rooftop patio. Google Rating: 4.4★",
          "address": "101 Portland St",
          "city": "Toronto",
          "latitude": 43.6450,
          "longitude": -79.4026,
          "category": "Food",
          "cost": "$25",
          "sub_category": "European"
        },
        {
          "id": "el-catrin-distillery",
          "title": "El Catrin Destileria",
          "description": "Lively Mexican venue in Toronto's historic Distillery District, serving premium mezcal cocktails and gourmet street tacos on a giant heated patio. Google Rating: 4.3★",
          "address": "18 Tank House Lane",
          "city": "Toronto",
          "latitude": 43.6503,
          "longitude": -79.3596,
          "category": "Food",
          "cost": "$28",
          "sub_category": "Mexican"
        },
        {
          "id": "la-carnita-downtown",
          "title": "La Carnita Street Tacos",
          "description": "Vibrant street-art-themed spot serving gourmet tacos, freshly fried churros, and premium craft margaritas. Google Rating: 4.2★",
          "address": "104 John St",
          "city": "Toronto",
          "latitude": 43.6469,
          "longitude": -79.3907,
          "category": "Food",
          "cost": "$22",
          "sub_category": "Mexican"
        },
        {
          "id": "campechano-adelaide",
          "title": "Campechano Taqueria",
          "description": "Highly regarded, cozy Mexican spot serving authentic street-style steak, pork, and fish tacos on fresh house-pressed corn tortillas. Google Rating: 4.5★",
          "address": "504 Adelaide St W",
          "city": "Toronto",
          "latitude": 43.6453,
          "longitude": -79.4013,
          "category": "Food",
          "cost": "$18",
          "sub_category": "Mexican"
        },
        {
          "id": "amsterdam-brewhouse",
          "title": "Amsterdam BrewHouse Patio",
          "description": "Massive lakeside craft brewery patio on the Toronto waterfront, serving local craft beers, pub burgers, and wood-fired pizzas. Google Rating: 4.4★",
          "address": "245 Queens Quay W",
          "city": "Toronto",
          "latitude": 43.6385,
          "longitude": -79.3845,
          "category": "Food",
          "cost": "$20",
          "sub_category": "Pubs & Patios"
        },
        {
          "id": "port-restaurant-pickering",
          "title": "Port Restaurant & Patio",
          "description": "Chic waterfront restaurant overlooking Frenchman's Bay in Pickering, serving fresh seafood, local draft taps, and cocktails. Google Rating: 4.4★",
          "address": "1289 Wharf St",
          "city": "Pickering",
          "latitude": 43.8155,
          "longitude": -79.0825,
          "category": "Food",
          "cost": "$32",
          "sub_category": "Pubs & Patios"
        },
        {
          "id": "son-of-a-peach-burlington",
          "title": "Son of a Peach Pizzeria",
          "description": "Trendy Burlington spot serving premium gourmet wood-fired pizzas, local craft beers, and covered garden patio tables. Google Rating: 4.5★",
          "address": "2049 Pine St",
          "city": "Burlington",
          "latitude": 43.3250,
          "longitude": -79.7995,
          "category": "Food",
          "cost": "$18",
          "sub_category": "Pubs & Patios"
        }
      ],
      "stay": stays
    }

def main():
    logging.info("Starting local OCI sync backup pipeline...")

    # 1. Initialize OCI Client using local config
    try:
        config = oci.config.from_file()
        oci_client = oci.object_storage.ObjectStorageClient(config)
        namespace = oci_client.get_namespace().data
        logging.info(f"OCI Authentication successful. Namespace: {namespace}")
    except Exception as e:
        logging.error(f"OCI Local Config Authentication failed: {e}")
        return

    # 2. Fetch, Clean, and Validate Dynamic Events
    existing_events = []
    try:
        response = oci_client.get_object(namespace, BUCKET_NAME, EVENTS_FILE_NAME)
        existing_json = response.data.text
        existing_events = json.loads(existing_json)
        logging.info(f"Retrieved {len(existing_events)} existing events from OCI.")
    except Exception as e:
        logging.warning(f"No existing events file found or failed to read: {e}. Starting fresh.")

    new_events = fetch_live_events()
    if new_events:
        validated_new_events = validate_and_clean_events(new_events)
        active_events = merge_and_prune_events(existing_events, validated_new_events)
        logging.info(f"Validation & merge completed. Final rolling event list count: {len(active_events)}")
        
        # Prepare for upload
        events_json = json.dumps(active_events, indent=2, ensure_ascii=False)
        
        # Upload events.json
        try:
            oci_client.put_object(
                namespace_name=namespace,
                bucket_name=BUCKET_NAME,
                object_name=EVENTS_FILE_NAME,
                put_object_body=events_json.encode('utf-8'),
                content_type="application/json"
            )
            logging.info(f"Successfully uploaded {EVENTS_FILE_NAME} to OCI.")
        except Exception as upload_err:
            logging.error(f"Failed to upload events: {upload_err}")
    else:
        logging.warning("No events were fetched. Skipping events upload.")

    # 3. Retrieve existing static registry from OCI to preserve data in case Gemini fails
    existing_registry = {}
    try:
        registry_obj = oci_client.get_object(namespace, BUCKET_NAME, REGISTRY_FILE_NAME)
        existing_registry = json.loads(registry_obj.data.text)
        logging.info("Successfully retrieved existing static registry from OCI.")
    except Exception as e:
        logging.warning(f"Could not retrieve existing static registry from OCI (falling back to baseline): {e}")

    # Compile Stays
    existing_stays = existing_registry.get("stay", [])
    logging.info("Waiting 12 seconds to avoid Gemini rate limits...")
    time.sleep(12)
    dynamic_stays = fetch_live_stays()
    final_stays = merge_registry_items(BASELINE_STAYS, existing_stays, dynamic_stays)
    
    # Get baseline explore and food items
    baseline_registry = get_static_registry_data([])
    baseline_explore = baseline_registry.get("explore", [])
    baseline_food = baseline_registry.get("food", [])
    
    # Compile Landmarks & Nature Trails (separating them from trip plans/mosques in explore list)
    existing_explore = existing_registry.get("explore", [])
    baseline_landmarks = [p for p in baseline_explore if p.get("sub_category") in ("Landmarks", "Nature Trails")]
    existing_landmarks = [p for p in existing_explore if p.get("sub_category") in ("Landmarks", "Nature Trails")]
    final_landmarks = merge_registry_items(baseline_landmarks, existing_landmarks)
    
    # Compile Food (Restaurants)
    existing_food = existing_registry.get("food", [])
    final_food = merge_registry_items(baseline_food, existing_food)
    
    registry_data = {
        "explore": final_landmarks,
        "food": final_food,
        "stay": final_stays
    }
    
    # Compile Trip Plans: Extract existing, crawl new, merge
    existing_warm_trips = [p for p in existing_explore if p.get("id", "").endswith("-warm")]
    existing_cold_trips = [p for p in existing_explore if p.get("id", "").endswith("-cold")]
    
    # Warm trip plans
    logging.info("Waiting 12 seconds to avoid Gemini rate limits...")
    time.sleep(12)
    warm_trips = fetch_live_trip_plans("warm")
    final_warm_trips = merge_registry_items([], existing_warm_trips, warm_trips)
    registry_data["explore"].extend(final_warm_trips)
    
    # Cold trip plans
    logging.info("Waiting 12 seconds to avoid Gemini rate limits...")
    time.sleep(12)
    cold_trips = fetch_live_trip_plans("cold")
    final_cold_trips = merge_registry_items([], existing_cold_trips, cold_trips)
    registry_data["explore"].extend(final_cold_trips)
    
    # Mosques: Extract existing, crawl new, merge
    existing_mosques = [p for p in existing_explore if p.get("sub_category") == "Religious Landmarks"]
    logging.info("Waiting 12 seconds to avoid Gemini rate limits...")
    time.sleep(12)
    dynamic_mosques = fetch_live_religious_landmarks()
    final_mosques = merge_registry_items(BASELINE_RELIGIOUS_LANDMARKS, existing_mosques, dynamic_mosques)
    registry_data["explore"].extend(final_mosques)
        
    registry_json = json.dumps(registry_data, indent=2, ensure_ascii=False)
    
    try:
        oci_client.put_object(
            namespace_name=namespace,
            bucket_name=BUCKET_NAME,
            object_name=REGISTRY_FILE_NAME,
            put_object_body=registry_json.encode('utf-8'),
            content_type="application/json"
        )
        logging.info(f"Successfully uploaded {REGISTRY_FILE_NAME} to OCI.")
    except Exception as upload_err:
        logging.error(f"Failed to upload static registry: {upload_err}")

    logging.info("Local OCI Sync completed.")

if __name__ == "__main__":
    main()
