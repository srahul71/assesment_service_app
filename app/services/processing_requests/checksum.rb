module ProcessingRequests
  class Checksum
    def self.call(payload)
      normalized = JSON.generate(deep_sort(payload.deep_stringify_keys))
      Digest::SHA256.hexdigest(normalized)
    end

    def self.deep_sort(value)
      case value
      when Hash
        value.keys.sort.each_with_object({}) do |key, result|
          result[key] = deep_sort(value[key])
        end
      when Array
        value.map { |item| deep_sort(item) }
      else
        value
      end
    end
    private_class_method :deep_sort
  end
end
