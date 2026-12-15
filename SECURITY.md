# Security policy · Güvenlik

This developer preview has not received an independent security audit. Use only on a trusted LAN. Review the source and installation scripts before granting administrator access. Local signatures and build checksums do not verify publisher identity.

- The supervisor opens the Mac LAN address on UDP/TCP 53 and TCP 80/443. The worker and tpws drop privileges. The loopback helper uses TCP 19082. The configured PS5 IPv4 and the Mac are accepted. An IP address can be reassigned and does not authenticate a physical device.
- Ordinary DNS goes to the router. Discord control lookups use external DNS over HTTPS providers. Local state includes LAN addresses, counters and the last console traffic timestamp. The app remembers the last configured console IP in user preferences.
- Quick access is optional. The system XPC listener checks the user ID and signing requirement. Its interface reads the saved IP and starts or stops one fixed service. The launch daemon registration persists across reboots. Revoke with the documented control-only command.
- If a security issue is suspected, restore console DNS, stop the relay and disable quick access. Use GitHub private vulnerability reporting when enabled. If unavailable, request a private contact without publishing vulnerability details. Never post raw logs, tokens, private keys, addresses or screenshots with account details.

Güvenlik bildirimleri için varsa GitHub’ın özel bildirim kanalını kullanın. Yoksa ayrıntı vermeden özel iletişim kanalı isteyin. Parola, ağ adresi veya hesap bilgisi paylaşmayın.

During setup the app reads the existing IPv4 ARP cache locally and filters it by interface, subnet and [IEEE MA-L](https://standards-oui.ieee.org/oui/oui.csv) prefixes. It does not upload the cache or store hardware addresses. Suggestions can be stale. Always verify the address on the PS5.

If the ARP lookup returns no candidates, setup or refresh can send a single PS5 SRCH broadcast on the selected private IPv4 interface (RFC 1918, /16 through /30, UDP 9302). The app waits up to 1.2 seconds for at most 32 packets. The request contains no account data. No wake or pairing messages are sent. Replies are unauthenticated and may be spoofed. Only use the app on trusted networks and verify each suggested address on the console.
