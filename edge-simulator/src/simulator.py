import json
import os
import ssl
import time
import uuid
import paho.mqtt.client as mqtt
from datetime import datetime, timezone
from dotenv import load_dotenv

load_dotenv()  # Load environment variables from .env file

# Initial required environment variables
ENDPOINT = os.environ["IOT_ENDPOINT"]
CLIENT_ID = os.environ["IOT_CLIENT_ID"]
PORT = int(os.getenv("IOT_PORT", "8883"))
TOPIC = os.environ["IOT_TOPIC"]
CA_PATH = os.getenv("IOT_CA_PATH", "certs/AmazonRootCA1.pem")
CERT_PATH = os.getenv("IOT_CERT_PATH", "certs/device.pem.crt")
KEY_PATH = os.getenv("IOT_KEY_PATH", "certs/private.pem.key")

# Define callback functions for MQTT events
def on_connect(client, userdata, flags, reason_code, properties):
    """Callback function for MQTT connection."""
    print(f"Connected with result code {reason_code}")

def on_publish(client, userdata, mid, reason_code, properties):
    """Callback function for MQTT publish."""
    print(f"Message published with ID {mid} to AWS")

# Define a function to build a serialization event payload
def build_serialization_event(seq):
    """Builds a serialization event payload."""
    event = {
        "event_id": str(uuid.uuid4()),
        "plant" : "madrid",
        "line" : "line-01",
        "gtin": "12345678901234",
        "serial_number": f"{seq:012d}",
        "batch_id": "A171226",
        "exp_date": "2027-12-31",
        "status": "commissioned",
        "timestamp": datetime.now(timezone.utc).isoformat(),
    }
    return event

# Initialize MQTT client with the specified callback API version and client ID
client = mqtt.Client(
    callback_api_version=mqtt.CallbackAPIVersion.VERSION2,
    client_id=CLIENT_ID,
)


client.tls_set(
    ca_certs=CA_PATH,
    certfile=CERT_PATH,
    keyfile=KEY_PATH,
    cert_reqs=ssl.CERT_REQUIRED,
    tls_version=ssl.PROTOCOL_TLSv1_2,
)

client.on_connect = on_connect
client.on_publish = on_publish

client.connect(ENDPOINT, PORT, keepalive=60)
client.loop_start()

for i in range(1, 6):
    payload = json.dumps(build_serialization_event(i))
    info = client.publish(TOPIC, payload=payload, qos=1)
    info.wait_for_publish(timeout=5)
    time.sleep(1)

client.loop_stop()
client.disconnect()