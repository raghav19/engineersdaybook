# A throwaway OpenBao. systemd decrypts the unseal key with the TPM, only for this service.
storage "raft" {
  path = "/var/lib/guardrails-test/bao"
  node_id = "laptop"
}

listener "tcp" {
  address = "127.0.0.1:18200"
  tls_disable = true
}

api_addr = "http://127.0.0.1:18200"
cluster_addr = "http://127.0.0.1:18201"

seal "static" {
  current_key_id = "test-1"
  current_key = "file:///run/credentials/guardrails-test-bao.service/unseal"
}
