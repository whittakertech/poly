# frozen_string_literal: true

# Type-safe INNER JOIN generation for polymorphic `belongs_to` associations.
#
# Including this module defines a `joins_<association>` class method for every
# polymorphic `belongs_to` declared *before* the include.
#
#     class Status < ApplicationRecord
#       belongs_to :resource, polymorphic: true
#       include Poly::Joins
#     end
#
#     Status.joins_resource(Account)
#
# The target model must declare the inverse association
# (`has_many :statuses, as: :resource`), otherwise `Poly::PolymorphicJoinError`
# is raised.
module Poly::Joins
  extend ActiveSupport::Concern

  # @!scope class
  # @!method joins_resource(klass)
  #   Generated for each polymorphic `belongs_to`; shown here for
  #   `belongs_to :resource, polymorphic: true`.
  #   Builds an INNER JOIN from this model to `klass`'s base class, matching
  #   both the `_id` and `_type` columns.
  #   @param klass [Class<ActiveRecord::Base>] the owning model to join to
  #   @return [ActiveRecord::Relation]
  #   @raise [Poly::PolymorphicJoinError] if `klass` is not an ActiveRecord
  #     model or does not declare the inverse association

  included do
    define_polymorphic_joins!
  end

  class_methods do
    # Defines `joins_<association>(klass)` for each polymorphic `belongs_to`.
    # Runs automatically when the module is included; idempotent, so calling it
    # again after declaring more associations only adds the missing methods.
    #
    # @return [void]
    def define_polymorphic_joins!
      reflect_on_all_associations(:belongs_to).each do |assoc|
        next unless assoc.options[:polymorphic]

        reflection = assoc
        assoc_name = reflection.name
        method_name = :"joins_#{assoc_name}"

        next if singleton_class.method_defined?(method_name)

        define_singleton_method(method_name) do |klass|
          raise Poly::PolymorphicJoinError, 'Expected an ActiveRecord model' unless klass <= ActiveRecord::Base

          base_klass = klass.base_class

          unless join_allowed?(klass, as: assoc_name)
            raise Poly::PolymorphicJoinError,
                  "Polymorphic join requires #{base_klass} to declare: " \
                  "has_many :#{name.underscore.pluralize}, as: :#{assoc_name}"
          end

          source = arel_table
          target = base_klass.arel_table

          joins(
            source.join(target)
                  .on(source["#{assoc_name}_id"].eq(target[:id])
                    .and(source["#{assoc_name}_type"].eq(base_klass.polymorphic_name)))
                  .join_sources
          )
        end
      end
    end

    private

    def join_allowed?(klass, as:)
      klass.reflect_on_all_associations.any? do |assoc|
        next false unless assoc.options[:as] == as
        next false unless %i[has_many has_one].include? assoc.macro

        assoc.klass == self
      end
    end
  end
end
