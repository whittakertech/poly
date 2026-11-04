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

  # @!scope class
  # @!method poly_role(assoc_name, max_length: 64, immutable: false)
  #   Declares a role column on a polymorphic `belongs_to`. Roles are stripped
  #   and downcased before validation, must contain only lowercase letters, digits and
  #   underscores, and are required.
  #
  #       poly_role :schedulable    # expects a schedulable_role column
  #       poly_role :resource       # expects a resource_role column
  #   @param assoc_name [Symbol] the polymorphic association the role belongs to
  #   @param max_length [Integer] maximum role length
  #   @param immutable [Boolean] reject changes to the role once persisted
  #   @return [void]

  # @!scope class
  # @!method for_role(role)
  #   Scope: records whose role column equals `role`, normalized the same way.
  #   @param role [String, Symbol]
  #   @return [ActiveRecord::Relation]

  class_methods do
    # Declares a role column on a polymorphic belongs_to.
    #   poly_role :schedulable    -> expects schedulable_role column
    #   poly_role :resource       -> expects resource_role column
    def poly_role(assoc_name, max_length: 64, immutable: false)
      role_col = :"#{assoc_name}_role"

      validates role_col,
                presence: true,
                format: { with: /\A[a-z0-9_]+\z/ },
                length: { maximum: max_length }

      before_validation { public_send(:"#{role_col}=", public_send(role_col).to_s.strip.downcase.presence) }

      scope :for_role, ->(role) { where(role_col => role.to_s.strip.downcase) }
      poly_role_immutability!(role_col) if immutable
    end

    private

    def poly_role_immutability!(role_col)
      validate(on: :update) do
        errors.add(role_col, 'cannot be changed once set') if will_save_change_to_attribute?(role_col)
      end
    end
  end
end
