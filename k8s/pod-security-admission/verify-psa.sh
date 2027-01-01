#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== Verifying Pod Security Admission Manifests ==="

ruby -ryaml -e '
dir = ARGV[0]
errors = []

yaml_files = Dir.glob(File.join(dir, "*.yaml")).sort
if yaml_files.empty?
  abort("No YAML manifests found in #{dir}")
end

ns_enforced = false
deployment_count = 0

yaml_files.each do |file|
  docs = YAML.load_stream(File.read(file)).compact
  puts "Parsed #{File.basename(file)} (#{docs.size} document(s))"

  docs.each do |doc|
    kind = doc["kind"]
    name = doc.dig("metadata", "name") || "<unnamed>"

    case kind
    when "Namespace"
      labels = doc.dig("metadata", "labels") || {}
      if labels["pod-security.kubernetes.io/enforce"] == "restricted"
        ns_enforced = true
        puts "  [PASS] Namespace #{name} enforces restricted Pod Security Standard"
      else
        errors << "Namespace #{name} does not set pod-security.kubernetes.io/enforce=restricted"
      end
    when "Deployment"
      deployment_count += 1
      pod_spec = doc.dig("spec", "template", "spec") || {}
      pod_sc = pod_spec["securityContext"] || {}

      errors << "#{name}: automountServiceAccountToken must be false" unless pod_spec["automountServiceAccountToken"] == false
      errors << "#{name}: pod securityContext.runAsNonRoot must be true" unless pod_sc["runAsNonRoot"] == true
      errors << "#{name}: pod securityContext.runAsUser must be > 0" unless pod_sc["runAsUser"].is_a?(Integer) && pod_sc["runAsUser"] > 0
      errors << "#{name}: pod seccompProfile.type must be RuntimeDefault" unless pod_sc.dig("seccompProfile", "type") == "RuntimeDefault"

      (pod_spec["containers"] || []).each do |c|
        cname = c["name"]
        csc = c["securityContext"] || {}
        errors << "#{name}/#{cname}: allowPrivilegeEscalation must be false" unless csc["allowPrivilegeEscalation"] == false
        errors << "#{name}/#{cname}: readOnlyRootFilesystem must be true" unless csc["readOnlyRootFilesystem"] == true
        drops = csc.dig("capabilities", "drop") || []
        errors << "#{name}/#{cname}: must drop ALL capabilities" unless drops.include?("ALL")
      end
      puts "  [PASS] Deployment #{name} meets restricted PSA invariants" if errors.empty?
    when "AdmissionConfiguration"
      plugin = (doc["plugins"] || []).find { |p| p["name"] == "PodSecurity" }
      if plugin && plugin.dig("configuration", "defaults", "enforce") == "restricted"
        puts "  [PASS] AdmissionConfiguration defaults PodSecurity enforce=restricted"
      else
        errors << "AdmissionConfiguration missing PodSecurity restricted default"
      end
    end
  end
end

errors << "Missing Namespace manifest enforcing restricted PSA" unless ns_enforced
errors << "Expected at least one hardened Deployment manifest" unless deployment_count >= 1

unless errors.empty?
  warn "PSA verification FAILED:"
  errors.each { |e| warn "  - #{e}" }
  exit 1
end

puts "All Pod Security Admission checks PASSED."
' "${SCRIPT_DIR}"
