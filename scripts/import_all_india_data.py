"""
Optional Helper: Merge any downloaded India Health Centres CSV (e.g. from Kaggle/data.gov.in)
into carenear_app/assets/data/india_hospitals.json before building.
Usage: python3 import_all_india_data.py path/to/geocode_health_centre.csv
"""
import csv, json, sys

if len(sys.argv) < 2:
    print("Usage: python3 import_all_india_data.py <csv_path>")
    sys.exit(1)

csv_path = sys.argv[1]
json_path = "../carenear_app/assets/data/india_hospitals.json"

with open(json_path, "r", encoding="utf-8") as f:
    existing = json.load(f)

seen = {h["name"].strip().lower() for h in existing}
added = 0

with open(csv_path, "r", encoding="utf-8", errors="ignore") as f:
    reader = csv.DictReader(f)
    for idx, row in enumerate(reader):
        name = (row.get("Facility Name") or row.get("facility_name") or row.get("name") or "").strip()
        lat = row.get("Latitude") or row.get("latitude") or row.get("lat")
        lng = row.get("Longitude") or row.get("longitude") or row.get("lon")
        if not name or not lat or not lng or name.lower() in seen:
            continue
        try:
            lat_f, lng_f = float(lat), float(lng)
        except ValueError:
            continue
        addr_parts = [row.get("District Name") or row.get("district") or "", row.get("State Name") or row.get("state") or ""]
        addr = ", ".join([p.strip() for p in addr_parts if p and p.strip()]) or "India"
        existing.append({
            "id": f"csv_{idx}",
            "name": name,
            "address": addr,
            "phone": (row.get("Telephone") or row.get("phone") or "").strip(),
            "latitude": lat_f,
            "longitude": lng_f,
            "category": "Govt",
            "isEmergency": True,
            "isGovt": True,
            "source": "govtOffline"
        })
        seen.add(name.lower())
        added += 1

with open(json_path, "w", encoding="utf-8") as f:
    json.dump(existing, f, ensure_ascii=False)

print(f"Merged {added} records. Total offline hospitals: {len(existing)}")
