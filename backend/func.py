import io
import json
import logging
import os
import sys
import datetime
import urllib.request
import urllib.parse

# Try importing OCI, Gemini, and FDK (fallback to mock/local settings for testing if not installed)
try:
    import oci
except ImportError:
    oci = None

try:
    import google.generativeai as genai
except ImportError:
    genai = None

try:
    from fdk import response
except ImportError:
    # Define a mock response helper for local testing
    class MockResponse:
        def Response(self, ctx, response_data, headers=None):
            return {"response_data": response_data, "headers": headers}
    response = MockResponse()

# Configure logging
logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(levelname)s - %(message)s')

def get_gemini_client(api_key):
    """Initialize and return the Gemini model client."""
    if genai is None:
        raise ImportError("google-generativeai package is not installed.")
    
    genai.configure(api_key=api_key)
    # We use gemini-1.5-flash for speed and reliability, and enable search grounding tool
    model = genai.GenerativeModel(
        model_name='gemini-2.5-flash',
        tools='google_search'
    )
    return model

def fetch_events_via_gemini_search(model, target_cities):
    """Use Gemini with Google Search grounding to discover and structure upcoming GTA events."""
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

    Return ONLY the raw JSON array. Do not wrap it in markdown code fences, and do not include extra conversational text.
    """
    
    logging.info("Calling Gemini API with Google Search grounding...")
    try:
        res = model.generate_content(prompt, request_options={"timeout": 120})
        text_content = res.text.strip()
        
        # Strip markdown code blocks if the model ignored instructions and returned them
        if text_content.startswith("```"):
            # find first newline and strip up to it, and remove trailing ```
            lines = text_content.splitlines()
            if lines[0].startswith("```json") or lines[0].startswith("```"):
                text_content = "\n".join(lines[1:-1]) if lines[-1].startswith("```") else "\n".join(lines[1:])
        
        events = json.loads(text_content)
        logging.info(f"Successfully fetched and parsed {len(events)} events via Gemini Search.")
        return events
    except Exception as e:
        logging.error(f"Error generating events via Gemini: {e}")
        return []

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

def double_llm_verification(events, model):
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
        res = model.generate_content(validation_prompt, request_options={"timeout": 120})
        text = res.text.strip()
        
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

def validate_and_clean_events(events, model):
    """Run all validation pipelines on the events list."""
    # 1. Run Double LLM Check
    verified_events = double_llm_verification(events, model)
    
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

def get_object_storage_client():
    """Instantiate OCI Object Storage client using Instance Principals (or fallback to local config)."""
    if oci is None:
        raise ImportError("oci package is not installed.")
        
    try:
        # Authentication via Instance Principals / Dynamic Group
        signer = oci.auth.signers.get_resource_principals_signer()
        client = oci.object_storage.ObjectStorageClient(config={}, signer=signer)
        logging.info("Authenticated with OCI using Instance Principals.")
        return client
    except Exception as e:
        logging.warning(f"Instance Principals authentication failed: {e}. Attempting local config fallback...")
        try:
            # Fallback to local config (~/.oci/config)
            config = oci.config.from_file()
            client = oci.object_storage.ObjectStorageClient(config)
            logging.info("Authenticated with OCI using local config profile.")
            return client
        except Exception as local_err:
            logging.error(f"Failed to authenticate with OCI: {local_err}")
            raise local_err

def upload_to_object_storage(client, namespace, bucket_name, object_name, data_bytes):
    """Upload data bytes directly to OCI Object Storage bucket."""
    try:
        logging.info(f"Uploading {object_name} to bucket {bucket_name} in namespace {namespace}...")
        client.put_object(
            namespace_name=namespace,
            bucket_name=bucket_name,
            object_name=object_name,
            put_object_body=data_bytes,
            content_type="application/json"
        )
        logging.info("Upload completed successfully.")
        return True
    except Exception as e:
        logging.error(f"Failed to upload to Object Storage: {e}")
        return False

def merge_and_prune_events(existing_events, new_events):
    """Merge existing and new events by unique 'id' and prune events older than 90 days."""
    merged = {e["id"]: e for e in existing_events}
    for e in new_events:
        merged[e["id"]] = e
        
    today = datetime.date.today()
    three_months_ago = today - datetime.timedelta(days=90)
    
    active_and_history = []
    for e in merged.values():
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

def handler(ctx, data=None):
    """FDK entrypoint handler."""
    logging.info("OCI Function execution started.")
    
    # Retrieve configurations from environment
    gemini_key = os.environ.get("GEMINI_API_KEY")
    bucket_name = os.environ.get("OCI_BUCKET_NAME", "toronto_connect_bucket")
    object_name = os.environ.get("OCI_OBJECT_NAME", "gta_events.json")
    
    # Target cities in the GTA
    target_cities = [
        "Toronto", "Mississauga", "Brampton", "Vaughan", 
        "Markham", "Richmond Hill", "Oakville", "Burlington", 
        "Pickering", "Oshawa"
    ]
    
    if not gemini_key:
        logging.error("GEMINI_API_KEY is not configured in the function environment variables.")
        return response.Response(
            ctx, response_data=json.dumps({"error": "Missing GEMINI_API_KEY config"}),
            headers={"Content-Type": "application/json"}
        )
        
    try:
        # Initialize Gemini client
        model = get_gemini_client(gemini_key)
        
        # Fetch events using web grounding
        events = fetch_events_via_gemini_search(model, target_cities)
        
        if not events:
            raise RuntimeError("No events could be retrieved from the pipeline.")
            
        # Authenticate with OCI
        oci_client = get_object_storage_client()
        namespace = oci_client.get_namespace().data

        # Read existing events from OCI bucket
        existing_events = []
        try:
            res_obj = oci_client.get_object(namespace, bucket_name, object_name)
            existing_events = json.loads(res_obj.data.text)
            logging.info(f"Found {len(existing_events)} existing events in OCI.")
        except Exception as e:
            logging.warning(f"Failed to read existing events from bucket (likely does not exist yet): {e}")

        # Clean and validate new fetched events
        validated_new_events = validate_and_clean_events(events, model)
        
        # Merge and prune to rolling 3-month history
        active_events = merge_and_prune_events(existing_events, validated_new_events)
        logging.info(f"Validation & merge completed. Final rolling event list count: {len(active_events)}")
        
        # Prepare data for upload
        json_data = json.dumps(active_events, indent=2, ensure_ascii=False)
        data_bytes = json_data.encode('utf-8')
        
        upload_success = upload_to_object_storage(oci_client, namespace, bucket_name, object_name, data_bytes)
        
        if upload_success:
            return response.Response(
                ctx, response_data=json.dumps({"status": "success", "count": len(clean_events), "object": object_name}),
                headers={"Content-Type": "application/json"}
            )
        else:
            return response.Response(
                ctx, response_data=json.dumps({"status": "failure", "error": "Object Storage upload failed"}),
                headers={"Content-Type": "application/json"}
            )
            
    except Exception as err:
        logging.error(f"Pipeline error: {err}")
        return response.Response(
            ctx, response_data=json.dumps({"status": "error", "message": str(err)}),
            headers={"Content-Type": "application/json"}
        )

# For local testing convenience
if __name__ == "__main__":
    # Mock context for local execution
    class MockContext:
        def __init__(self):
            pass
            
    mock_ctx = MockContext()
    # Check if run locally and api key is present
    api_key = os.environ.get("GEMINI_API_KEY")
    if api_key:
        print("Running pipeline test locally...")
        # Since we run locally, we will write to a local file instead of OCI if OCI config fails
        try:
            model = get_gemini_client(api_key)
            cities = ["Toronto", "Mississauga", "Brampton"]
            results = fetch_events_via_gemini_search(model, cities)
            existing_results = []
            if os.path.exists("gta_events_test.json"):
                try:
                    with open("gta_events_test.json", "r") as f:
                        existing_results = json.load(f)
                except Exception:
                    pass
            validated_new = validate_and_clean_events(results, model)
            active_results = merge_and_prune_events(existing_results, validated_new)
            print(f"Retrieved & merged {len(active_results)} rolling events. Sample title: '{active_results[0]['title']}'")
            # Write to a local test file
            with open("gta_events_test.json", "w") as f:
                json.dump(active_results, f, indent=2)
            print("Successfully wrote events to gta_events_test.json")
        except Exception as ex:
            print("Local execution failed:", ex)
    else:
        print("GEMINI_API_KEY environment variable not found. Cannot run local test.")
