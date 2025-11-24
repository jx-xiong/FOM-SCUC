import requests
import gzip
import shutil
import json
import os
import argparse



url = "https://axavier.org/UnitCommitment.jl/0.4/instances/matpower"
local_dir = "instances/matpower"
extend_dir = "instances/matpower_extend"
instance_name = "case1354pegase"
file_format = f"2017-11-{{:02d}}.json.gz"
day_base = 10
NUM_DAY = 4

parser = argparse.ArgumentParser(description="combine load and reserve data from multiple days into a single extended instance")
parser.add_argument("--days", type=int, default=NUM_DAY, help="number of days to combine (default: 4)")
parser.add_argument("--instance", type=str, default=instance_name, help="instance name (default: case1354pegase)")

args = parser.parse_args()
NUM_DAY = args.days
instance_name = args.instance

# download the file for each day in November
# for day in range(1, NUM_DAY):
for day in range(day_base, day_base + NUM_DAY):
    file_url = f"{url}/{instance_name}/{file_format.format(day)}"
    local_filename = f"{local_dir}/{instance_name}/{file_format.format(day)}"
    
    # check if file already exists
    try:
        with open(local_filename, 'rb'):
            print(f"{local_filename} already exists, skipping download.")
            # continue
    except FileNotFoundError:
        response = requests.get(file_url, stream=True)
        if response.status_code == 200:
            with open(local_filename, 'wb') as f:
                shutil.copyfileobj(response.raw, f)
            print(f"Downloaded {local_filename}")
        else:
            print(f"Failed to download {file_url}")
    
        
    # Optionally, decompress the .gz file
    decompressed_filename = local_filename[:-3]  # Remove .gz extension
    with gzip.open(local_filename, 'rb') as f_in:
        with open(decompressed_filename, 'wb') as f_out:
            shutil.copyfileobj(f_in, f_out)
    print(f"Decompressed to {decompressed_filename}")
        
    

file_name = f"{local_dir}/{instance_name}/{file_format.format(day_base)[:-3]}"
with open(file_name, 'r') as f:
    data1 = json.load(f)


# for day in range(2, NUM_DAY):
for day in range(day_base+1, day_base + NUM_DAY):
    file_name = f"{local_dir}/{instance_name}/{file_format.format(day)[:-3]}"
    with open(file_name, 'r') as f:
        data_day = json.load(f)
    for bus in data_day["Buses"].keys():
        load_day = data_day["Buses"][bus]["Load (MW)"]
        if type(load_day) is list:
            if day < NUM_DAY-1:
                data1["Buses"][bus]["Load (MW)"] = data1["Buses"][bus]["Load (MW)"][:-12] + load_day
            else:
                data1["Buses"][bus]["Load (MW)"] = data1["Buses"][bus]["Load (MW)"][:-12] + load_day[:-12]
                data1['Parameters']['Time horizon (h)'] = len(data1["Buses"][bus]["Load (MW)"])
    
    for r in data_day["Reserves"].keys():
        res_day = data_day["Reserves"][r]["Amount (MW)"]
        if type(res_day) is list:
            if day < NUM_DAY-1:
                data1["Reserves"][r]["Amount (MW)"] = data1["Reserves"][r]["Amount (MW)"][:-12] + res_day
            else:
                data1["Reserves"][r]["Amount (MW)"] = data1["Reserves"][r]["Amount (MW)"][:-12] + res_day[:-12]



os.makedirs(f"{extend_dir}/{instance_name}", exist_ok=True)

extended_filename = f"{extend_dir}/{instance_name}/{file_format.format(day_base)}"
with gzip.open(extended_filename, 'wt', encoding='utf-8') as f:
    json.dump(data1, f)
