#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== Verifying Cluster RBAC Least-Privilege Policies ==="

ruby -ryaml -e '
dir = ARGV[0]
errors = []

yaml_files = Dir.glob(File.join(dir, "*.yaml")).sort
abort("No YAML manifests found in #{dir}") if yaml_files.empty?

dangerous_verbs = %w[* escalate bind impersonate]
dangerous_resources = %w[* pods/exec pods/attach pods/portforward]

sa_count = 0
role_count = 0
binding_count = 0

yaml_files.each do |file|
  docs = YAML.load_stream(File.read(file)).compact
  puts "Parsed #{File.basename(file)} (#{docs.size} document(s))"

  docs.each do |doc|
    kind = doc["kind"]
    name = doc.dig("metadata", "name") || "<unnamed>"

    case kind
    when "ServiceAccount"
      sa_count += 1
      if doc["automountServiceAccountToken"] == false
        puts "  [PASS] ServiceAccount #{name} disables automountServiceAccountToken"
      else
        errors << "ServiceAccount #{name}: automountServiceAccountToken must be false"
      end
    when "Role", "ClusterRole"
      role_count += 1
      (doc["rules"] || []).each do |rule|
        api_groups = rule["apiGroups"] || []
        resources = rule["resources"] || []
        verbs = rule["verbs"] || []
        resource_names = rule["resourceNames"] || []

        errors << "#{kind} #{name}: wildcard apiGroups (*) forbidden" if api_groups.include?("*")
        (resources & dangerous_resources).each do |r|
          errors << "#{kind} #{name}: dangerous/wildcard resource #{r} forbidden"
        end
        (verbs & dangerous_verbs).each do |v|
          errors << "#{kind} #{name}: dangerous/wildcard verb #{v} forbidden"
        end

        if resources.include?("secrets")
          if kind == "ClusterRole"
            errors << "ClusterRole #{name}: cluster-wide access to secrets is forbidden"
          elsif resource_names.empty? || (verbs - ["get"]).any?
            errors << "Role #{name}: secrets access must be scoped to resourceNames and get-only"
          end
        end
      end
      puts "  [PASS] #{kind} #{name} satisfies least-privilege rules"
    when "RoleBinding", "ClusterRoleBinding"
      binding_count += 1
      ref_name = doc.dig("roleRef", "name")
      if ref_name == "cluster-admin"
        errors << "#{kind} #{name}: binding to cluster-admin is forbidden"
      else
        puts "  [PASS] #{kind} #{name} binds #{ref_name}"
      end
    end
  end
end

errors << "Expected at least one ServiceAccount" if sa_count == 0
errors << "Expected at least one Role/ClusterRole" if role_count == 0
errors << "Expected at least one RoleBinding/ClusterRoleBinding" if binding_count == 0

unless errors.empty?
  warn "RBAC verification FAILED:"
  errors.each { |e| warn "  - #{e}" }
  exit 1
end

puts "All Cluster RBAC checks PASSED."
' "${SCRIPT_DIR}"
