# frozen_string_literal: true

# Role semantics for a polymorphic `belongs_to`: a normalized, validated
# `<association>_role` column that says what part the association plays
# ("this is the *primary* address, not just *an* address").
#
#     class Address < ApplicationRecord
#       belongs_to :resource, polymorphic: true
#       include Poly::Role
#       poly_role :resource   # expects a resource_role column
#     end
module Poly::Role
  extend ActiveSupport::Concern

  included do
    class_attribute :poly_role_associations, instance_accessor: false, default: []
    extend Poly::Role::Helpers
  end

  # @!scope class
  # @!method poly_role(assoc_name, max_length: 64, immutable: false, if: nil)
  #   Declares a role column on a polymorphic `belongs_to`. Roles are stripped
  #   and downcased before validation, must contain only lowercase letters, digits and
  #   underscores, and are required.
  #
  #       poly_role :schedulable    # expects a schedulable_role column
  #       poly_role :resource       # expects a resource_role column
  #
  #   Pass `if:` when only some rows carry a role (for example a model whose
  #   polymorphic owner is optional). The presence, format and length
  #   validations then apply only when the condition holds; normalization,
  #   {for_role} and `immutable:` behave exactly as without it.
  #
  #       poly_role :owner, if: :owned?
  #       poly_role :owner, if: -> { owner_type.present? }
  #   @param assoc_name [Symbol] the polymorphic association the role belongs to
  #   @param max_length [Integer] maximum role length
  #   @param immutable [Boolean] reject changes to the role once persisted
  #   @param if [Symbol, Proc, Array<Symbol, Proc>] condition(s), in the same
  #     forms ActiveModel's own `if:` accepts, gating the presence, format and
  #     length validations. Omitted, they always apply.
  #   @return [void]

  # @!scope class
  # @!method for_role(role)
  #   Scope: records whose role column equals `role`, normalized the same way.
  #   Bound to the FIRST `poly_role` declared on a model; a later declaration
  #   leaves it untouched and warns. Use {for_assoc_role} on models that
  #   declare more than one.
  #   @param role [String, Symbol]
  #   @return [ActiveRecord::Relation]

  # @!scope class
  # @!method for_assoc_role(role)
  #   Per-association scope, defined by every `poly_role :assoc` call as
  #   `for_<assoc>_role` (e.g. `for_taggable_role`); same normalization as
  #   `for_role`, but always bound to its own role column.
  #   @param role [String, Symbol]
  #   @return [ActiveRecord::Relation]

  module ClassMethods
    # Declares a role column on a polymorphic belongs_to.
    #   poly_role :schedulable    -> expects schedulable_role column
    #   poly_role :resource       -> expects resource_role column
    def poly_role(assoc_name, max_length: 64, immutable: false, **options)
      poly_role_check_options!(options)
      role_col = :"#{assoc_name}_role"

      poly_role_validations(role_col, max_length, options.slice(:if))
      poly_role_normalization!(role_col)
      poly_role_define_scopes(assoc_name, role_col)
      poly_role_immutability!(role_col) if immutable
    end
  end

  # Class-level helpers behind `poly_role` (kept out of `class_methods` for size).
  # @api private
  module Helpers
    private

    def poly_role_check_options!(options)
      unknown = options.keys - [:if]
      return if unknown.empty?

      raise ArgumentError, "unknown keyword#{'s' if unknown.size > 1}: #{unknown.map(&:inspect).join(', ')}"
    end

    def poly_role_validations(role_col, max_length, conditions)
      validates role_col,
                presence: true,
                format: { with: /\A[a-z0-9_]+\z/ },
                length: { maximum: max_length },
                **conditions
    end

    def poly_role_normalization!(role_col)
      before_validation { public_send(:"#{role_col}=", public_send(role_col).to_s.strip.downcase.presence) }
    end

    def poly_role_define_scopes(assoc_name, role_col)
      matcher = ->(role) { where(role_col => role.to_s.strip.downcase) }
      scope :"for_#{assoc_name}_role", matcher
      scope :for_role, matcher if poly_role_associations.empty?
      poly_role_warn_shadowed(assoc_name)
      self.poly_role_associations = (poly_role_associations + [assoc_name.to_sym]).uniq
    end

    def poly_role_warn_shadowed(assoc_name)
      first = poly_role_associations.first
      return if first.nil? || poly_role_associations.include?(assoc_name.to_sym)

      warn "[Poly] #{name || inspect} declares poly_role :#{assoc_name} after :#{first}; " \
           "for_role stays bound to :#{first}. Use for_#{assoc_name}_role for :#{assoc_name}."
    end

    def poly_role_immutability!(role_col)
      validate(on: :update) do
        errors.add(role_col, 'cannot be changed once set') if will_save_change_to_attribute?(role_col)
      end
    end
  end
end
