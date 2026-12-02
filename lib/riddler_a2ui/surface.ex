defmodule RiddlerA2UI.Surface do
  @moduledoc """
  One A2UI message written for a presented screen, and what it left out.

    * `:surface_id` - the A2UI surface the message is for.
    * `:message` - the message, a string-keyed map ready to encode as JSON.
    * `:unmapped` - each part of the answer the message does not carry, in
      document order: `%{"key" => key, "type" => type, "reason" => reason}`.
      For an element, `"key"` and `"type"` are the element's; for a part of
      the answer that is not an element, `"key"` is `nil` and `"type"` names
      the part (`"title"`, `"back"` or `"progress"`); for a finding, `"type"`
      is `"finding"` and `"key"` is the element key it names, or `nil`.
  """

  @enforce_keys [:surface_id, :message, :unmapped]
  defstruct [:surface_id, :message, :unmapped]

  @typedoc "An entry of `:unmapped`."
  @type unmapped :: %{required(String.t()) => String.t() | nil}

  @type t :: %__MODULE__{
          surface_id: String.t(),
          message: map(),
          unmapped: [unmapped()]
        }
end
