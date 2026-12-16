namespace :data do
  desc "Check modeled data integrity and print an actionable survey worklist"
  task check: :environment do
    checker = DataIntegrityCheck.new
    findings = checker.findings

    %w[error warning].each do |severity|
      puts "#{severity.capitalize}s"
      selected = findings.select { |finding| finding[:severity] == severity }
      if selected.empty?
        puts "  No #{severity}s."
        next
      end

      selected.each do |finding|
        puts "  #{finding[:check]}: #{finding[:description]}"
        finding[:records].each do |record|
          puts "    - #{record[:label]} (record ##{record[:id]})"
        end
      end
    end

    puts "Deferred checks (not run)"
    DataIntegrityCheck::DEFERRED_CHECKS.each do |deferred|
      puts "  #{deferred[:check]}: #{deferred[:reason]}"
    end
  end
end
