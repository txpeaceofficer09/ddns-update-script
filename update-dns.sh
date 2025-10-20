#!/bin/bash

CONFIG_FILE="he_domains.conf"
HE_UPDATE_URL="https://dyn.dns.he.net/nic/update"

log_message() {
	echo "$(date '+%Y-%m-%d %H:%M:%S') - $1"
}

# Get current public IPv4 address
log_message "Retrieving current public IPv4 address..."
CURRENT_IPV4=$(curl -s -4 https://api.ipify.org)

if [ -z "$CURRENT_IPV4" ]; then
	log_message "Error: Could not retrieve current IPv4 address. Exiting."
	exit 1
fi

# Get current public IPv6 address
log_message "Retrieving current public IPv6 address..."
CURRENT_IPV6=$(curl -s -6 https://api6.ipify.org 2>/dev/null)

if [ -z "$CURRENT_IPV6" ]; then
	log_message "Warning: Could not retrieve current IPv6 address. IPv6 updates will be skipped."
fi

log_message "Public IPv4: $CURRENT_IPV4"
log_message "Public IPv6: ${CURRENT_IPV6:-[Skipped]}"

update_he_record() {
	local HOSTNAME=$1
	local KEY=$2
	local IP_ADDRESS=$3
	local IP_VERSION=$4 # "IPv4" or "IPv6"

	# Skip update if IP address is empty (e.g., failed IPv6 retrieval)
	if [ -z "$IP_ADDRESS" ]; then
		log_message "Skip $IP_VERSION update for $HOSTNAME: No address available."
		return
	fi

	UPDATE_URL="${HE_UPDATE_URL}?hostname=${HOSTNAME}&password=${KEY}&myip=${IP_ADDRESS}"

	RESPONSE=$(curl -s "$UPDATE_URL")

	if [[ "$RESPONSE" == "good "* || "$RESPONSE" == "nochg "* ]]; then
		log_message "✅ $IP_VERSION Update for $HOSTNAME: Success. Response: $RESPONSE"
	elif [[ "$RESPONSE" == "nohost"* ]]; then
		log_message "⚠️ $IP_VERSION Update for $HOSTNAME: Failed. Hostname not found or not set for DDNS: $RESPONSE"
	else
		log_message "❌ $IP_VERSION Update for $HOSTNAME: Failed. Response: $RESPONSE"
	fi
}

if [ ! -f "$CONFIG_FILE" ]; then
	log_message "Error: Configuration file $CONFIG_FILE not found. Exiting."
	exit 1
fi

log_message "Starting update process for domains listed in $CONFIG_FILE"

while IFS=',' read -r HOSTNAME DDNS_KEY || [ -n "$HOSTNAME" ]; do

	# Remove leading/trailing whitespace from variables
	HOSTNAME=$(echo "$HOSTNAME" | xargs)
	DDNS_KEY=$(echo "$DDNS_KEY" | xargs)

	# Skip comments and empty lines
	if [[ "$HOSTNAME" =~ ^#.* ]] || [ -z "$HOSTNAME" ]; then
		continue
	fi

	# Check for missing key
	if [ -z "$DDNS_KEY" ]; then
		log_message "Error: Missing DDNS_KEY for $HOSTNAME. Skipping."
		continue
	fi

	log_message "--- Processing $HOSTNAME ---"

	# Perform IPv4 update
	update_he_record "$HOSTNAME" "$DDNS_KEY" "$CURRENT_IPV4" "IPv4"

	# Perform IPv6 update (only if an IPv6 address was found)
	if [ ! -z "$CURRENT_IPV6" ]; then
		update_he_record "$HOSTNAME" "$DDNS_KEY" "$CURRENT_IPV6" "IPv6"
	fi

done < "$CONFIG_FILE"

log_message "Update script finished."
