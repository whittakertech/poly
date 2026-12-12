# frozen_string_literal: true

# Write-time owner stamping: projects a resource's root owner onto the row
# itself (`owner_type`/`owner_id` by default) before validation, so ownership
# queries need no traversal. Poly stamps; it never infers or enforces policy.
#
#     class Coin < ApplicationRecord
#       belongs_to :resource, polymorphic: true
#       include Poly::Owners
#       poly_owner :resource, owner: -> { ledger.account }
#     end
module Poly::Owners
  extend ActiveSupport::Concern

  # @!scope class
  # rubocop:disable Layout/LineLength
  # @!method poly_owner(assoc_name, owner:, type_column: :owner_type, id_column: :owner_id, allow_nil: true, immutable: false)
  # rubocop:enable Layout/LineLength
  #   Declares owner columns populated before validation.
  #
  #       poly_owner :resource, owner: -> { ledger.account }
  #       poly_owner :resource, owner: :account
  #   @param assoc_name [Symbol] a polymorphic `belongs_to` declared on this model
  #   @param owner [Proc, Symbol, String, ActiveRecord::Base] a lambda evaluated
  #     on the record, a method name sent to it, or the owner itself
  #   @param type_column [Symbol] column receiving the owner's base class name
  #   @param id_column [Symbol] column receiving the owner's id
  #   @param allow_nil [Boolean] permit the owner to resolve to `nil`
  #   @param immutable [Boolean] reject owner changes once persisted
  #   @raise [ArgumentError] if `owner` is nil or `assoc_name` is not a
  #     polymorphic `belongs_to`
  #   @return [void]

  class_methods do
    # Declares owner columns populated before validation.
    #   poly_owner :resource, owner: -> { ledger.account }
    #   poly_owner :resource, owner: :account
    def poly_owner(assoc_name, owner:, type_column: :owner_type, id_column: :owner_id,
                   allow_nil: true, immutable: false)
      raise ArgumentError, 'owner is required' if owner.nil?

      assoc = reflect_on_association(assoc_name.to_sym)
      unless assoc&.macro == :belongs_to && assoc.options[:polymorphic]
        raise ArgumentError, "#{name} must declare belongs_to :#{assoc_name}, polymorphic: true"
      end

      before_validation { Poly::Owners.apply_owner(self, owner, type_column, id_column, allow_nil: allow_nil) }
      poly_owner_immutability!(type_column, id_column) if immutable
    end

    private

    def poly_owner_immutability!(type_column, id_column)
      validate(on: :update) do
        if will_save_change_to_attribute?(type_column) || will_save_change_to_attribute?(id_column)
          errors.add(:base, 'owner cannot be changed once set')
        end
      end
    end
  end

  # Resolves `owner` for `record` and writes its type and id to the owner
  # columns. Called from the `before_validation` hook `poly_owner` installs.
  #
  # @param record [ActiveRecord::Base]
  # @param owner [Proc, Symbol, String, ActiveRecord::Base] see `poly_owner`
  # @param type_column [Symbol]
  # @param id_column [Symbol]
  # @param allow_nil [Boolean]
  # @raise [ArgumentError] if the owner is not a persisted ActiveRecord model,
  #   or resolves to `nil` while `allow_nil` is false
  # @return [void]
  def self.apply_owner(record, owner, type_column, id_column, allow_nil: true)
    resolved = resolve_owner(record, owner)
    if resolved.nil?
      assign_nil_owner(record, type_column, id_column, allow_nil: allow_nil)
    elsif resolved.is_a?(ActiveRecord::Base)
      raise ArgumentError, 'owner must be persisted' unless resolved.persisted?

      record.public_send(:"#{type_column}=", resolved.class.polymorphic_name)
      record.public_send(:"#{id_column}=", resolved.id)
    else
      raise ArgumentError, "owner must resolve to an ActiveRecord::Base, got #{resolved.class}"
    end
  end

  # Clears both owner columns, or raises if a nil owner is not allowed.
  #
  # @param record [ActiveRecord::Base]
  # @param type_column [Symbol]
  # @param id_column [Symbol]
  # @param allow_nil [Boolean]
  # @raise [ArgumentError] if `allow_nil` is false
  # @return [void]
  def self.assign_nil_owner(record, type_column, id_column, allow_nil:)
    raise ArgumentError, 'owner resolved to nil' unless allow_nil

    record.public_send(:"#{type_column}=", nil)
    record.public_send(:"#{id_column}=", nil)
  end

  # Evaluates a `poly_owner` `owner:` spec against `record`: Procs are
  # instance-exec'd, Symbols/Strings are sent as method names, anything else
  # is returned as-is.
  #
  # @param record [ActiveRecord::Base]
  # @param owner [Proc, Symbol, String, Object]
  # @return [Object, nil]
  def self.resolve_owner(record, owner)
    case owner
    when Proc
      record.instance_exec(&owner)
    when Symbol, String
      record.public_send(owner)
    else
      owner
    end
  end
end
