# frozen_string_literal: true

# Migration helpers that keep the schema for polymorphic resource, role, owner
# and stack columns consistent across tables. Mix into a migration (or call
# from `create_table`/`change_table` blocks). Each column helper accepts either
# a table builder or a table name.
module Poly::Migration
  # Table-builder helper (create_table/change_table):
  #   poly_resource t, :resource
  # Direct helper (add_column style):
  #   poly_resource :coins, :resource
  #
  # @param table_or_builder [ActiveRecord::ConnectionAdapters::TableDefinition, Symbol, String]
  # @param name [Symbol] association name; adds `name_type` and `name_id`
  # @param null [Boolean]
  # @param id_type [Symbol] column type for the id (`:string` for UUID keys)
  # @return [void]
  def poly_resource(table_or_builder, name, null: true, id_type: :string)
    if table_builder?(table_or_builder)
      table_or_builder.references name, polymorphic: true, null: null, type: id_type
    else
      add_column table_or_builder, :"#{name}_type", :string, null: null
      add_column table_or_builder, :"#{name}_id", id_type, null: null
    end
  end

  # Table-builder helper (create_table/change_table):
  #   poly_role t, :resource
  # Direct helper (add_column style):
  #   poly_role :coins, :resource
  #
  # @param table_or_builder [ActiveRecord::ConnectionAdapters::TableDefinition, Symbol, String]
  # @param name [Symbol] association name; adds a `name_role` string column
  # @param null [Boolean]
  # @return [void]
  def poly_role(table_or_builder, name, null: true)
    if table_builder?(table_or_builder)
      table_or_builder.string :"#{name}_role", null: null
    else
      add_column table_or_builder, :"#{name}_role", :string, null: null
    end
  end

  # Table-builder helper (create_table/change_table):
  #   poly_owner t
  # Direct helper (add_column style):
  #   poly_owner :coins
  #
  # @param table_or_builder [ActiveRecord::ConnectionAdapters::TableDefinition, Symbol, String]
  # @param type_column [Symbol]
  # @param id_column [Symbol]
  # @param id_type [Symbol]
  # @param null [Boolean]
  # @return [void]
  def poly_owner(table_or_builder, type_column: :owner_type, id_column: :owner_id, id_type: :string, null: true)
    if table_builder?(table_or_builder)
      table_or_builder.string type_column, null: null
      table_or_builder.public_send(id_type, id_column, null: null)
    else
      add_column table_or_builder, type_column, :string, null: null
      add_column table_or_builder, id_column, id_type, null: null
    end
  end

  # Stack columns (golden-child history): the prime marker and the audit edge.
  # Table-builder helper (create_table/change_table):
  #   poly_stack t
  # Direct helper (add_column style):
  #   poly_stack :statuses
  #
  # @param table_or_builder [ActiveRecord::ConnectionAdapters::TableDefinition, Symbol, String]
  # @param id_type [Symbol] type of `superseded_by_id`
  # @return [void]
  def poly_stack(table_or_builder, id_type: :string)
    if table_builder?(table_or_builder)
      table_or_builder.boolean :is_prime, null: false, default: false
      table_or_builder.public_send(id_type, :superseded_by_id, null: true)
    else
      add_column table_or_builder, :is_prime, :boolean, null: false, default: false
      add_column table_or_builder, :superseded_by_id, id_type, null: true
    end
  end

  # Adds an index over a resource's type and id columns.
  #
  # @param table [Symbol, String]
  # @param name [Symbol] association name
  # @param unique [Boolean]
  # @param where [String, nil] partial-index predicate
  # @param index_name [String, nil]
  # @param columns [Array<Symbol>, nil] override the indexed columns
  # @return [void]
  def poly_resource_index(table, name, unique: false, where: nil, index_name: nil, columns: nil)
    add_index table, columns || [:"#{name}_type", :"#{name}_id"],
              unique: unique, where: where, name: index_name
  end

  # Partial unique index enforcing exactly one prime per (resource, role).
  #
  # @param table [Symbol, String]
  # @param name [Symbol] association name
  # @return [void]
  def poly_prime_index(table, name = :resource)
    poly_resource_index table, name,
                        unique: true, where: 'is_prime',
                        index_name: "index_#{table}_prime",
                        columns: [:"#{name}_type", :"#{name}_id", :"#{name}_role"]
  end

  # Adds an index over the owner type and id columns.
  #
  # @param table [Symbol, String]
  # @param type_column [Symbol]
  # @param id_column [Symbol]
  # @param unique [Boolean]
  # @param where [String, nil] partial-index predicate
  # @param index_name [String, nil]
  # @return [void]
  def poly_owner_index(table, type_column: :owner_type, id_column: :owner_id, unique: false, where: nil,
                       index_name: nil)
    add_index table, [type_column, id_column], unique: unique, where: where, name: index_name
  end

  private

  def table_builder?(value)
    value.respond_to?(:references)
  end
end
