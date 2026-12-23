# Probe-only shim for non-main Ractor walls in the current gem set.
#
# lutaml 0.12.36 MappingRule.custom_method_arity memoises arity in a
# class-level @custom_method_arities hash (written from workers ->
# Ractor::IsolationError; filed lutaml/lutaml#1800). Keep a per-Ractor
# cache in workers.

require "lutaml/model"

module LutamlCustomMethodArityRactorFix
  def custom_method_arity(klass, method_name)
    per_klass =
      if Ractor.current == Ractor.main
        (@custom_method_arities ||= {}.compare_by_identity)
      else
        Ractor.current[:__lutaml_custom_method_arities__] ||=
          {}.compare_by_identity
      end
    cache = (per_klass[klass] ||= {}.compare_by_identity)
    cached = cache[method_name]
    return cached if cached

    begin
      arity = klass.instance_method(method_name).parameters.size
    rescue NameError
      arity = nil
    end
    cache[method_name] = arity
    arity
  end
end

Lutaml::Model::MappingRule.singleton_class.prepend(
  LutamlCustomMethodArityRactorFix,
)
