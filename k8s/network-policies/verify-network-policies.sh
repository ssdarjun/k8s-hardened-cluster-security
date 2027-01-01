#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== Verifying Kubernetes Network Policies ==="

ruby -ryaml -e '
dir = ARGV[0]
errors = []

yaml_files = Dir.glob(File.join(dir, "*.yaml")).sort
abort("No YAML manifests found in #{dir}") if yaml_files.empty?

has_default_deny = false
has_dns_egress = false
has_myapp_egress = false
has_backend_ingress = false

yaml_files.each do |file|
  docs = YAML.load_stream(File.read(file)).compact
  puts "Parsed #{File.basename(file)} (#{docs.size} document(s))"

  docs.each do |doc|
    next unless doc["kind"] == "NetworkPolicy"

    name = doc.dig("metadata", "name") || "<unnamed>"
    spec = doc["spec"] || {}
    types = spec["policyTypes"] || []
    selector = spec["podSelector"]

    if selector == {} && types.include?("Ingress") && types.include?("Egress") && spec["ingress"].nil? && spec["egress"].nil?
      has_default_deny = true
      puts "  [PASS] Default-deny policy (#{name}) blocks all Ingress & Egress"
    end

    # Ensure every allow rule specifies explicit ports and peers (no blank wildcard allow)
    (spec["ingress"] || []).each do |rule|
      errors << "#{name}: ingress rule missing explicit from peers" if (rule["from"] || []).empty?
      errors << "#{name}: ingress rule missing explicit ports" if (rule["ports"] || []).empty?
      if selector == { "matchLabels" => { "app" => "backend" } } &&
         (rule["from"] || []).any? { |p| p.dig("podSelector", "matchLabels", "app") == "my-app" } &&
         (rule["ports"] || []).any? { |p| p["port"] == 8081 }
        has_backend_ingress = true
        puts "  [PASS] Explicit backend ingress policy (#{name}) restricted to my-app:8081"
      end
    end

    (spec["egress"] || []).each do |rule|
      errors << "#{name}: egress rule missing explicit to peers" if (rule["to"] || []).empty?
      errors << "#{name}: egress rule missing explicit ports" if (rule["ports"] || []).empty?
      if (rule["ports"] || []).any? { |p| p["port"] == 53 }
        has_dns_egress = true
        puts "  [PASS] Scoped DNS egress policy (#{name}) targets port 53"
      end
      if selector == { "matchLabels" => { "app" => "my-app" } } &&
         (rule["to"] || []).any? { |p| p.dig("podSelector", "matchLabels", "app") == "backend" } &&
         (rule["ports"] || []).any? { |p| p["port"] == 8081 }
        has_myapp_egress = true
        puts "  [PASS] Explicit my-app egress policy (#{name}) restricted to backend:8081"
      end
    end
  end
end

errors << "Missing default-deny-all NetworkPolicy" unless has_default_deny
errors << "Missing scoped DNS egress NetworkPolicy" unless has_dns_egress
errors << "Missing my-app -> backend egress NetworkPolicy" unless has_myapp_egress
errors << "Missing backend <- my-app ingress NetworkPolicy" unless has_backend_ingress

unless errors.empty?
  warn "NetworkPolicy verification FAILED:"
  errors.each { |e| warn "  - #{e}" }
  exit 1
end

puts "All NetworkPolicy checks PASSED."
' "${SCRIPT_DIR}"
