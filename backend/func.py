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
    For local community events, prioritize and search extensively for events catering to specific cultural communities such as Bangladeshi, Indian, and Chinese, while also including a general representation of other ethnic and general-audience community events.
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
        "target_communities": ["South Asian", "Indian"] // List of target cultural, ethnic, or linguistic groups that this event specifically caters to or is organized by (e.g. ["South Asian", "Indian", "Bangladeshi"], ["East Asian", "Chinese"], ["Italian"], ["Greek"], ["Caribbean"], ["Filipino"]). Default to ["General"] if general audience.
      }}
    ]

    Return ONLY the raw JSON array. Do not wrap it in markdown code fences, and do not include extra conversational text.
    """
    
    logging.info("Calling Gemini API with Google Search grounding...")
    try:
        res = model.generate_content(prompt)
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

def purge_expired_events(events):
    """Filter out events where the end_date has already passed relative to Toronto local time."""
    today = datetime.date.today()
    active_events = []
    
    for event in events:
        end_date_str = event.get("end_date")
        if not end_date_str:
            end_date_str = event.get("start_date")
            
        if end_date_str:
            try:
                end_date = datetime.datetime.strptime(end_date_str, "%Y-%m-%d").date()
                if end_date >= today:
                    active_events.append(event)
                else:
                    logging.info(f"Purging expired event: {event.get('title')} (Ended on {end_date_str})")
            except ValueError:
                # If date format is corrupt, keep it or skip it? Let's keep it to avoid losing valid data
                active_events.append(event)
        else:
            active_events.append(event)
            
    return active_events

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
            
        # Clean & Purge expired events
        clean_events = purge_expired_events(events)
        logging.info(f"Active events count: {len(clean_events)}")
        
        # Prepare data for upload
        json_data = json.dumps(clean_events, indent=2, ensure_ascii=False)
        data_bytes = json_data.encode('utf-8')
        
        # Authenticate with OCI and upload
        oci_client = get_object_storage_client()
        # Retrieve the namespace for Object Storage
        namespace = oci_client.get_namespace().data
        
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
            active_results = purge_expired_events(results)
            print(f"Retrieved {len(active_results)} active events. Sample title: '{active_results[0]['title']}'")
            # Write to a local test file
            with open("gta_events_test.json", "w") as f:
                json.dump(active_results, f, indent=2)
            print("Successfully wrote events to gta_events_test.json")
        except Exception as ex:
            print("Local execution failed:", ex)
    else:
        print("GEMINI_API_KEY environment variable not found. Cannot run local test.")
