# Run by lua/rails_erb.lua through `bin/rails runner`: prints, as JSON, the names that can
# be completed in this app's views.
require "json"

Rails.application.eager_load!
Rails.application.reload_routes_unless_loaded if Rails.application.respond_to?(:reload_routes_unless_loaded)

root = Rails.root.to_s
usable = ->(name) { name.match?(/\A[a-z]\w*[?]?\z/) }
in_app = ->(method) { method.source_location&.first.to_s.start_with?("#{root}/app", "#{root}/lib") }

view = (defined?(ApplicationController) ? ApplicationController : ActionController::Base).view_context_class
routes = Rails.application.routes.named_routes.helper_names.reject { |n| n.match?(/\A(new_|edit_)?(rails|turbo)_|\Aupdate_rails_/) }

helpers = view.public_instance_methods.filter_map do |name|
  next if !usable.(name) || Object.method_defined?(name)
  method = view.instance_method(name)
  owner = method.owner.name.to_s
  next unless owner.match?(/Helper/) || in_app.(method) || ApplicationController._helper_methods.include?(name)
  params = method.parameters.filter_map { |_, n| n if n&.match?(/\w/) }.join(", ")
  { name: name, detail: params.empty? ? owner : "(#{params})" }
end
helpers += %w[params flash request session cookies content_for yield].map { |n| { name: n, detail: "Rails" } }
helpers += routes.map { |n| { name: n, detail: "route" } }

models = ActiveRecord::Base.descendants.reject { |m| m.abstract_class? || m.name.nil? }.filter_map do |model|
  next unless Object.const_source_location(model.name)&.first.to_s.start_with?("#{root}/app")
  columns = model.columns.map { |c| { name: c.name, detail: c.type } }
  assocs = model.reflect_on_all_associations.map do |a|
    { name: a.name, detail: a.macro, type: (a.klass.name rescue nil), many: a.collection? }
  end
  methods = model.public_instance_methods.select { |n| usable.(n) && in_app.(model.instance_method(n)) }
                 .map { |n| { name: n, detail: model.name } }
  [ model.name, { columns: columns, associations: assocs, methods: methods } ]
rescue ActiveRecord::ActiveRecordError
  nil # database not running or not migrated
end.to_h

current = if defined?(Current) && Current.respond_to?(:defaults)
  (Current.singleton_methods(false) + Current.public_instance_methods(false)).select { |n| usable.(n) }.uniq
end

form = ActionView::Helpers::FormBuilder.public_instance_methods(false).select { |n| usable.(n) && !n.match?(/\?|to_|field_helpers/) } |
       ActionView::Helpers::FormBuilder.field_helpers.map(&:to_sym)

puts "RAILS_ERB_JSON" + JSON.generate(helpers: helpers.uniq { |h| h[:name].to_s }, models: models,
                                      current: current || [], form: form)
