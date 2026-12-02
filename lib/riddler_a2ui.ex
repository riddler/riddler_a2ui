defmodule RiddlerA2UI do
  @moduledoc """
  A spike: can a screen Riddler presents be drawn by an official A2UI renderer.

  The question is answered by one pure function from a presented screen to an
  A2UI surface, proven with the official React renderer in a browser. The
  spike ends in a written report that recommends keeping the code, seeding a
  package from it, or dropping it. The package depends on `riddler` only,
  stays at version 0.0.0 and is never published.

  ## The surface

  `surface/2` takes the answer `Riddler.Journey.present/3` returns for a
  screen and writes one A2UI version 1.0 `createSurface` message for the basic
  catalog, carrying the whole component tree and the initial data model:

  | Presented element | A2UI component |
  |---|---|
  | `heading` | `Text`, its text after Markdown heading markers |
  | `text` | `Text`, the `caption` variant for the `caption` style |
  | `image` | `Image` |
  | `divider` | `Divider` |
  | `link` | a borderless `Button` that calls `openUrl` |
  | `text_question` | `TextField`; `DateTimeInput` for the date and time formats; `Slider` for the `slider` style |
  | `choice_question` | `ChoicePicker` |
  | `boolean_question` | `CheckBox` |
  | `secret_question` | `TextField` in its `obscured` variant |
  | `button` | `Button` whose action is an event named by its `outcome` |
  | `group` | `Column`, inside a `Card` for the `card` style, its title a leading `Text` |
  | `row` | `Row` with `justify`, `align` and each child's `weight` |

  Every question is bound under `/responses/KEY` in the surface's data model,
  and the data model starts with the value the question presents, where it
  presents one. A secret question presents none, and the surface carries
  none for it: no value is written for a secret question anywhere in what
  this module returns, and no screen is refused for showing one. What a
  visitor types into the obscured field rests in the renderer's data model
  until the submit.

  A button's event carries a submit as `Riddler.Journey.decode_submit/1`
  reads one: the screen's key, the button's outcome and the responses.

  An element of a type without a component here, and a part of the answer
  the surface does not draw, is listed in the result's `unmapped`, never
  dropped without a word.

  ## The findings

  `findings_update/3` writes the findings a submit raised as one
  `updateDataModel` message for the same surface. Each question checks the
  value at `/findings/KEY`, which the surface starts as valid and the update
  sets to the question's finding.

      iex> document =
      ...>   Riddler.Screens.Document.admit(%{
      ...>     "schema_version" => 2,
      ...>     "id" => "patron_registration",
      ...>     "screens" => [
      ...>       %{
      ...>         "key" => "patron_details",
      ...>         "elements" => [
      ...>           %{"type" => "text_question", "key" => "full_name", "label" => "Your name"}
      ...>         ]
      ...>       }
      ...>     ]
      ...>   })
      iex> {:ok, answer} = Riddler.Journey.present(document, {:screen, "patron_details"}, %{})
      iex> {:ok, %RiddlerA2UI.Surface{message: message}} = RiddlerA2UI.surface(answer)
      iex> message["createSurface"]["components"] |> Enum.map(& &1["component"])
      ["Column", "TextField"]
  """

  alias RiddlerA2UI.Findings
  alias RiddlerA2UI.Mapping
  alias RiddlerA2UI.Surface

  @version "1.0"
  @catalog_id "https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json"

  @typedoc """
  A presented answer, the value inside `{:ok, ...}` that
  `Riddler.Journey.present/3` returns.
  """
  @type answer :: map()

  @typedoc """
  `:surface_id`, the A2UI surface id to write, a string. A renderer holds a
  surface id unique for its lifetime; without one the screen's key is used.
  """
  @type option :: {:surface_id, String.t()}

  @doc """
  The A2UI version every message here is written at.
  """
  @spec a2ui_version() :: String.t()
  def a2ui_version, do: @version

  @doc """
  The id of the A2UI catalog every surface here is written for.
  """
  @spec catalog_id() :: String.t()
  def catalog_id, do: @catalog_id

  @doc """
  One `createSurface` message for a presented screen.

  Answers `{:ok, %RiddlerA2UI.Surface{}}` for a screen state, and
  `{:error, :not_a_screen}` for a waiting or done state or anything that is
  not a presented screen.
  """
  @spec surface(answer(), [option()]) :: {:ok, Surface.t()} | {:error, :not_a_screen}
  def surface(answer, opts \\ []) do
    with {:ok, screen, surface_id} <- screen_of(answer, opts) do
      %{components: components, data_model: data_model, unmapped: unmapped} =
        Mapping.map_screen(screen)

      message = %{
        "version" => @version,
        "createSurface" => %{
          "surfaceId" => surface_id,
          "catalogId" => @catalog_id,
          "components" => components,
          "dataModel" => data_model
        }
      }

      {:ok,
       %Surface{
         surface_id: surface_id,
         message: message,
         unmapped: unmapped ++ Mapping.unmapped_parts(answer)
       }}
    end
  end

  @doc """
  One `updateDataModel` message carrying a submit's findings to the surface
  `surface/2` wrote for the same answer and options.

  `findings` is a list of `Riddler.Finding` structs, or of findings in their
  data form, string-keyed. A finding that names no question on the screen,
  and a second finding for one question, are listed in `unmapped`.

  Answers `{:error, :not_a_screen}` as `surface/2` does, and
  `{:error, :not_findings}` where `findings` is not such a list.
  """
  @spec findings_update(answer(), [Riddler.Finding.t() | map()], [option()]) ::
          {:ok, Surface.t()} | {:error, :not_a_screen | :not_findings}
  def findings_update(answer, findings, opts \\ []) do
    with {:ok, screen, surface_id} <- screen_of(answer, opts),
         {:ok, findings} <- Findings.normalize(findings) do
      {value, unmapped} = Findings.to_data_model(Mapping.question_keys(screen), findings)

      message = %{
        "version" => @version,
        "updateDataModel" => %{
          "surfaceId" => surface_id,
          "path" => "/findings",
          "value" => value
        }
      }

      {:ok, %Surface{surface_id: surface_id, message: message, unmapped: unmapped}}
    end
  end

  defp screen_of(%{"state" => "screen", "screen" => %{"key" => key} = screen}, opts)
       when is_binary(key) and is_list(opts) do
    case Keyword.get(opts, :surface_id, key) do
      id when is_binary(id) -> {:ok, screen, id}
      _other -> {:error, :not_a_screen}
    end
  end

  defp screen_of(_answer, _opts), do: {:error, :not_a_screen}
end
