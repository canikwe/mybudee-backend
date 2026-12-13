# Writes the OpenAPI file from the request specs. It only runs with
# OPENAPI=1, so a plain `bundle exec rspec` leaves the file alone. Use
# bin/generate-api-docs, which writes a fresh file (to OPENAPI_PATH) and then
# replaces docs/api/openapi.yaml.
#
# CI regenerates the file and fails if it differs from the committed one.
return unless ENV['OPENAPI']

require 'rspec/openapi'

module OpenAPIDocs
  # Routes are grouped by the path segment after /api/v1, with these
  # exceptions, rather than by controller class name.
  TAGS = { 'login' => 'Auth', 'profile' => 'Users' }.freeze

  UNAUTHORIZED_EXAMPLE = { message: 'Please log in' }.freeze

  # Generated clients name their methods after these. A route missing from
  # this list gets no operation ID, and the committed_docs specs fail.
  OPERATION_IDS = {
    'post /api/v1/login' => 'login',
    'get /api/v1/profile' => 'getProfile',
    'get /api/v1/users' => 'listUsers',
    'post /api/v1/users' => 'createUser',
    'get /api/v1/users/{id}' => 'getUser',
    'patch /api/v1/users/{id}' => 'updateUser',
    'post /api/v1/contacts' => 'createContact',
    'patch /api/v1/contacts/{id}' => 'updateContact',
    'delete /api/v1/contacts/{id}' => 'deleteContact',
    'post /api/v1/reminders' => 'createReminder',
    'patch /api/v1/reminders/{id}' => 'updateReminder',
    'delete /api/v1/reminders/{id}' => 'deleteReminder',
    'post /api/v1/encounters' => 'createEncounter',
    'delete /api/v1/encounters/{id}' => 'deleteEncounter',
    'get /status' => 'getStatus'
  }.freeze

  # Each resource becomes one named schema, with the fields its serializer
  # sends. Arrays under these keys hold that resource, even when the specs
  # only saw them empty.
  RESOURCES = %w[User Contact Reminder Encounter].freeze
  COLLECTIONS = { users: 'User', contacts: 'Contact', reminders: 'Reminder', encounters: 'Encounter' }.freeze

  # Values the specs can't show all of. These match the periods
  # Reminder#is_due? handles.
  ENUMS = { 'Reminder' => { period: %w[daily weekly monthly yearly] } }.freeze

  COLUMN_TYPES = { string: 'string', text: 'string', integer: 'integer', boolean: 'boolean',
                   date: 'string', datetime: 'string' }.freeze

  module_function

  # The spec arrives with symbol keys.
  def post_process(spec)
    found = Hash.new { |hash, name| hash[name] = [] }
    spec.fetch(:paths, {}).each do |path, operations|
      resource = path.to_s.delete_prefix('/api/v1').split('/')[1]
      operations.each do |verb, operation|
        next unless operation.is_a?(Hash)

        id = OPERATION_IDS["#{verb} #{path}"]
        operation[:operationId] = id if id
        operation[:tags] = [TAGS.fetch(resource, resource.capitalize)]
        name_responses(operation)
        mark_protected(operation)
        name_resources(operation, found)
        add_request_enums(operation)
      end
    end

    spec[:components] ||= {}
    # When the specs write into an existing file (OPENAPI=1 without
    # bin/generate-api-docs), its responses already point to these schemas,
    # and rspec-openapi has merged what it recorded into them. Rebuild them
    # from that too, so no $ref is left without its schema.
    schemas = spec[:components][:schemas] || {}
    RESOURCES.each do |name|
      existing = schemas.dig(name.to_sym, :properties)
      found[name] << existing.slice(*fields(name)) if existing
    end
    # A run of only some specs can point to a resource it never saw, such as
    # the empty contacts in a login response. Build those from their
    # serializers alone, and the resources they include.
    loop do
      missing = (referenced(spec[:paths]) + found.keys.flat_map { |name| included(name) }).uniq - found.keys
      break if missing.empty?

      missing.each { |name| found[name] }
    end
    built = found.keys.to_h { |name| [name.to_sym, resource_schema(name, found[name])] }
    spec[:components][:schemas] = schemas.merge(built)
    %i[paths components].each { |key| spec[key] = deep_sort(spec[key]) if spec.key?(key) }
  end

  # Replaces every response object that has all of a resource's fields with a
  # $ref to that resource's schema, and keeps what each one looked like.
  def name_resources(operation, found)
    operation.fetch(:responses, {}).each_value do |response|
      content = response.dig(:content, :'application/json')
      content[:schema] = replace_resources(content[:schema], nil, found) if content&.key?(:schema)
    end
  end

  def replace_resources(schema, key, found)
    return schema unless schema.is_a?(Hash)

    case schema[:type]
    when 'array'
      items = replace_resources(schema[:items], nil, found)
      items = ref(COLLECTIONS[key]) if (items.nil? || items.empty?) && COLLECTIONS.key?(key)
      schema.merge(items: items)
    when 'object'
      properties = (schema[:properties] || {}).to_h { |name, value| [name, replace_resources(value, name, found)] }
      name = RESOURCES.find { |resource| (fields(resource) - properties.keys).empty? }
      return schema.merge(properties: properties) unless name

      found[name] << properties.slice(*fields(name))
      extra = properties.except(*fields(name))
      # POST /api/v1/contacts answers 200 with either the contact or an
      # error message, and the specs record both under one schema.
      return ref(name) if extra.empty?

      # Requiring the extra fields keeps a resource from matching both.
      { oneOf: [ref(name), { type: 'object', properties: extra, required: extra.keys.map(&:to_s).sort }] }
    else
      schema
    end
  end

  def ref(name)
    { '$ref': "#/components/schemas/#{name}" }
  end

  def fields(name)
    serializer = "#{name}Serializer".constantize
    (serializer._attributes + serializer._reflections.keys).map(&:to_sym)
  end

  # Merges what each response showed of a field. A field the specs only saw
  # as null takes its type from the database column.
  def resource_schema(name, seen)
    properties = fields(name).to_h do |field|
      values = seen.filter_map { |properties| properties[field] }
      typed = values.select { |value| value.key?(:type) || value.key?(:'$ref') }
                    .max_by { |value| [value.key?(:items) && value[:items].any? ? 1 : 0, value.to_s] }
      property = (typed || unseen_field(name, field)).except(:nullable)
      # nullable needs a type beside it, which a field never seen may not have.
      if property.key?(:type) && (values.empty? || values.any? { |value| value[:nullable] })
        property[:nullable] = true
      end
      property[:enum] = enum_for(ENUMS.dig(name, field), property) if ENUMS.dig(name, field)
      [field, property]
    end
    { type: 'object', properties: properties, required: fields(name).map(&:to_s).sort }
  end

  # The schema for a field no response showed with a value: an included
  # resource, the database column's type, or else any type.
  def unseen_field(name, field)
    return { type: 'array', items: ref(COLLECTIONS.fetch(field)) } if included(name).include?(COLLECTIONS[field])

    column = name.constantize.columns_hash[field.to_s]
    column ? { type: COLUMN_TYPES.fetch(column.type) } : {}
  end

  # The resources a resource's serializer includes, such as a contact's
  # encounters.
  def included(name)
    "#{name}Serializer".constantize._reflections.keys.filter_map { |key| COLLECTIONS[key.to_sym] }
  end

  # The resources a part of the spec points to.
  def referenced(value)
    case value
    when Hash
      value.flat_map do |key, child|
        key == :'$ref' ? RESOURCES & [child.to_s.delete_prefix('#/components/schemas/')] : referenced(child)
      end
    when Array then value.flat_map { |child| referenced(child) }
    else []
    end
  end

  # Request bodies stay inline, because create and update take different
  # fields, but their enums are the same.
  def add_request_enums(operation)
    body = operation.dig(:requestBody, :content, :'application/json', :schema)
    return unless body

    ENUMS.each do |name, enums|
      attributes = body.dig(:properties, name.underscore.to_sym, :properties)
      enums.each { |field, values| attributes[field][:enum] = enum_for(values, attributes[field]) if attributes&.key?(field) }
    end
  end

  # In OpenAPI 3.0, nullable doesn't loosen an enum, so a nullable field's
  # enum lists null too.
  def enum_for(values, property)
    property[:nullable] ? values + [nil] : values
  end

  # By default a response takes the name of whichever spec ran last, which
  # changes with the random spec order. Name it by its status instead.
  def name_responses(operation)
    operation.fetch(:responses, {}).each do |status, response|
      response[:description] = Rack::Utils::HTTP_STATUS_CODES.fetch(status.to_s.to_i)
    end
  end

  # A route the specs show answering 401 without a token needs one, so it is
  # marked as protected and its 401 body is shown. Routes that never answer
  # 401 stay public in the docs.
  def mark_protected(operation)
    unauthorized = operation.dig(:responses, :'401')
    # Say so explicitly for public routes, so generated clients and linters
    # don't have to guess.
    operation[:security] = unauthorized ? [{ bearerAuth: [] }] : []
    return unless unauthorized

    unauthorized.dig(:content, :'application/json')&.store(:example, UNAUTHORIZED_EXAMPLE)
  end

  # Properties otherwise come in the order the specs first sent them, which
  # also changes with the spec order.
  def deep_sort(value)
    case value
    when Hash then value.sort_by { |key, _| key.to_s }.to_h.transform_values { |v| deep_sort(v) }
    when Array then value.map { |v| deep_sort(v) }
    else value
    end
  end
end

RSpec::OpenAPI.path = ENV.fetch('OPENAPI_PATH', 'docs/api/openapi.yaml')
RSpec::OpenAPI.title = 'myBudee API'
RSpec::OpenAPI.application_version = 'v1'
RSpec::OpenAPI.openapi_version = '3.0.3'
RSpec::OpenAPI.comment = <<~COMMENT
  Generated from the request specs by rspec-openapi. Don't edit by hand;
  regenerate with:
    bin/generate-api-docs
COMMENT

# Relative, so the Swagger UI on each environment sends requests to that
# same environment.
RSpec::OpenAPI.servers = [{ url: '/' }]

RSpec::OpenAPI.security_schemes = {
  'bearerAuth' => {
    description: 'The token from POST /api/v1/login.',
    type: 'http',
    scheme: 'bearer',
    bearerFormat: 'JWT'
  }
}

# Recorded examples would hold Faker data that changes every run, and login
# responses would hold real tokens signed with the app's JWT secret. Keep
# only the schemas.
RSpec::OpenAPI.enable_example = false

RSpec::OpenAPI.post_process_hook = ->(_path, _records, spec) { OpenAPIDocs.post_process(spec) }
