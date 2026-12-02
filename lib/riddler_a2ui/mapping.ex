defmodule RiddlerA2UI.Mapping do
  @moduledoc false

  # From a presented screen to the A2UI basic catalog's components.
  #
  # Component ids: an element's component is `e_` and its key, and a
  # component an element needs beside its own is that id and a capitalized
  # suffix (`Label`, `Title`, `Column`). A presented key is held to
  # [a-z][a-z0-9_]*, so no element's id can meet another's, a helper's, or the
  # surface's `root`, and every id is a valid A2UI component id.

  @justify %{
    "start" => "start",
    "center" => "center",
    "end" => "end",
    "space_between" => "spaceBetween"
  }
  @align ["start", "center", "end", "stretch"]
  @image_variant %{
    "icon" => "icon",
    "avatar" => "avatar",
    "small" => "smallFeature",
    "medium" => "mediumFeature",
    "large" => "largeFeature",
    "banner" => "header"
  }
  @image_fit ["contain", "cover"]
  @date_formats %{
    "date" => {true, false},
    "time" => {false, true},
    "datetime" => {true, true}
  }
  @numeric_formats ["integer", "number"]

  @type result :: %{components: [map()], data_model: map(), unmapped: [map()]}

  @spec map_screen(map()) :: result()
  def map_screen(screen) do
    acc = %{
      screen: screen["key"],
      components: [],
      responses: %{},
      findings: %{},
      secrets: [],
      unmapped: []
    }

    {ids, acc} = map_children(elements(screen), :column, acc)
    root = %{"id" => "root", "component" => "Column", "children" => ids}

    %{
      components: [root | Enum.reverse(acc.components)],
      data_model: %{"responses" => without_secrets(acc), "findings" => acc.findings},
      unmapped: Enum.reverse(acc.unmapped)
    }
  end

  # Nothing is written where an obscured field is bound: a response at a
  # secret question's key is dropped whichever element wrote it.
  defp without_secrets(acc), do: Map.drop(acc.responses, acc.secrets)

  @spec question_keys(map()) :: [String.t()]
  def question_keys(screen) do
    screen |> map_screen() |> get_in([:data_model, "findings"]) |> Map.keys()
  end

  @spec unmapped_parts(map()) :: [map()]
  def unmapped_parts(answer) do
    title =
      case answer["screen"]["title"] do
        title when is_binary(title) -> [part("title", "the surface draws no screen title")]
        _none -> []
      end

    back =
      case answer["moves"] do
        %{"back" => true} -> [part("back", "the surface draws no way back")]
        _no_back -> []
      end

    progress =
      case answer do
        %{"progress" => %{}} -> [part("progress", "the surface draws no progress")]
        _no_progress -> []
      end

    title ++ back ++ progress
  end

  defp part(type, reason), do: %{"key" => nil, "type" => type, "reason" => reason}

  defp elements(%{"elements" => elements}) when is_list(elements), do: elements
  defp elements(_container), do: []

  defp map_children(elements, parent, acc) do
    {ids, acc} =
      Enum.reduce(elements, {[], acc}, fn element, {ids, acc} ->
        case map_element(element, acc) do
          {:ok, id, component, acc} ->
            {[id | ids], emit(acc, put_common(component, element, parent))}

          {:unmapped, reason, acc} ->
            {ids, unmapped(acc, element, reason)}
        end
      end)

    {Enum.reverse(ids), acc}
  end

  defp map_element(%{"type" => type, "key" => key} = element, acc)
       when is_binary(type) and is_binary(key) do
    map_typed(type, key, element, acc)
  end

  defp map_element(_element, acc), do: {:unmapped, "the element carries no key", acc}

  defp map_typed("heading", key, element, acc) do
    level = element["level"] |> clamp_level()
    text = String.duplicate("#", level) <> " " <> to_string(element["text"])
    {:ok, id(key), %{"component" => "Text", "text" => text}, acc}
  end

  defp map_typed("text", key, element, acc) do
    component =
      %{"component" => "Text", "text" => to_string(element["text"])}
      |> put_if(element["style"] == "caption", "variant", "caption")

    {:ok, id(key), component, acc}
  end

  defp map_typed("image", key, element, acc) do
    component =
      %{"component" => "Image", "url" => element["src"], "description" => element["alt"]}
      |> put_if(
        Map.has_key?(@image_variant, element["size"]),
        "variant",
        @image_variant[element["size"]]
      )
      |> put_if(element["fit"] in @image_fit, "fit", element["fit"])

    {:ok, id(key), component, acc}
  end

  defp map_typed("divider", key, _element, acc) do
    {:ok, id(key), %{"component" => "Divider"}, acc}
  end

  defp map_typed("link", key, element, acc) do
    {label_id, acc} = label(key, element["label"], acc)

    component = %{
      "component" => "Button",
      "variant" => "borderless",
      "child" => label_id,
      "action" => %{
        "functionCall" => %{"@call" => "openUrl", "args" => %{"url" => element["href"]}}
      }
    }

    {:ok, id(key), component, acc}
  end

  defp map_typed("button", key, element, acc) do
    {label_id, acc} = label(key, element["label"], acc)

    component =
      %{
        "component" => "Button",
        "child" => label_id,
        "action" => %{
          "event" => %{
            "name" => element["outcome"],
            "context" => %{
              "screen" => acc.screen,
              "outcome" => element["outcome"],
              "responses" => %{"@path" => "/responses"}
            }
          }
        }
      }
      |> put_if(element["style"] == "primary", "variant", "primary")

    {:ok, id(key), component, acc}
  end

  defp map_typed("text_question", key, element, acc) do
    format = element["format"]

    cond do
      Map.has_key?(@date_formats, format) ->
        {date, time} = @date_formats[format]

        %{
          "component" => "DateTimeInput",
          "label" => element["label"],
          "enableDate" => date,
          "enableTime" => time
        }
        |> put_if(is_binary(element["min"]), "min", element["min"])
        |> put_if(is_binary(element["max"]), "max", element["max"])
        |> question(key, element, acc)

      element["style"] == "slider" and format in @numeric_formats ->
        slider(key, element, acc)

      true ->
        %{
          "component" => "TextField",
          "label" => element["label"],
          "variant" => field_variant(element)
        }
        |> put_if(is_binary(element["placeholder"]), "placeholder", element["placeholder"])
        |> question(key, element, acc)
    end
  end

  defp map_typed("choice_question", key, element, acc) do
    options =
      element
      |> Map.get("answer_options", [])
      |> Enum.map(&%{"label" => &1["label"], "value" => &1["value"]})

    variant = if element["select"] == "many", do: "multipleSelection", else: "mutuallyExclusive"

    %{
      "component" => "ChoicePicker",
      "label" => element["label"],
      "variant" => variant,
      "options" => options
    }
    |> put_if(element["searchable"] == true, "filterable", true)
    |> question(key, element, acc)
  end

  defp map_typed("boolean_question", key, element, acc) do
    question(%{"component" => "CheckBox", "label" => element["label"]}, key, element, acc)
  end

  # The one question that never writes a value: whatever the element carries
  # beside its label, nothing of its response reaches the surface.
  defp map_typed("secret_question", key, element, acc) do
    component = %{
      "component" => "TextField",
      "label" => element["label"],
      "variant" => "obscured"
    }

    question(component, key, Map.delete(element, "value"), %{acc | secrets: [key | acc.secrets]})
  end

  defp map_typed("group", key, element, acc) do
    {ids, acc} = map_children(elements(element), :column, acc)

    {ids, acc} =
      case element["title"] do
        title when is_binary(title) ->
          title_id = id(key) <> "Title"

          {[title_id | ids],
           emit(acc, %{"id" => title_id, "component" => "Text", "text" => title})}

        _none ->
          {ids, acc}
      end

    column = %{"component" => "Column", "children" => ids}

    if element["style"] == "card" do
      column_id = id(key) <> "Column"
      acc = emit(acc, Map.put(column, "id", column_id))
      {:ok, id(key), %{"component" => "Card", "child" => column_id}, acc}
    else
      {:ok, id(key), column, acc}
    end
  end

  defp map_typed("row", key, element, acc) do
    {ids, acc} = map_children(elements(element), :row, acc)

    component =
      %{"component" => "Row", "children" => ids}
      |> put_if(
        Map.has_key?(@justify, element["justify"]),
        "justify",
        @justify[element["justify"]]
      )
      |> put_if(element["align"] in @align, "align", element["align"])

    {:ok, id(key), component, acc}
  end

  defp map_typed(_type, _key, _element, acc) do
    {:unmapped, "the basic catalog has no component for this element type", acc}
  end

  defp slider(key, %{"max" => max} = element, acc) when is_number(max) do
    min = if is_number(element["min"]), do: element["min"], else: 0

    %{"component" => "Slider", "label" => element["label"], "min" => min, "max" => max}
    |> put_steps(min, max, element["step"])
    |> question(key, element, acc)
  end

  defp slider(_key, _element, acc) do
    {:unmapped, "a slider needs a numeric max", acc}
  end

  # A2UI counts a slider's discrete divisions; a document writes the
  # increment. Written only where the increment divides the range.
  defp put_steps(component, min, max, step) when is_number(step) and step > 0 and max > min do
    steps = (max - min) / step

    if steps == Float.round(steps),
      do: Map.put(component, "steps", trunc(steps)),
      else: component
  end

  defp put_steps(component, _min, _max, _step), do: component

  defp field_variant(element) do
    cond do
      element["style"] == "multiline" -> "longText"
      element["format"] in @numeric_formats -> "number"
      true -> "shortText"
    end
  end

  defp question(component, key, element, acc) do
    component =
      component
      |> Map.put("value", %{"@path" => "/responses/" <> key})
      |> Map.put("@checks", [%{"condition" => %{"@path" => "/findings/" <> key}}])

    acc = %{acc | findings: Map.put(acc.findings, key, %{"valid" => true})}

    acc =
      case Map.fetch(element, "value") do
        {:ok, value} -> %{acc | responses: Map.put(acc.responses, key, initial(component, value))}
        :error -> acc
      end

    {:ok, id(key), component, acc}
  end

  # A choice picker reads a list of selected values; a single choice
  # presents one string.
  defp initial(%{"component" => "ChoicePicker"}, value) when is_binary(value), do: [value]
  defp initial(_component, value), do: value

  defp label(key, text, acc) do
    label_id = id(key) <> "Label"
    {label_id, emit(acc, %{"id" => label_id, "component" => "Text", "text" => to_string(text)})}
  end

  defp put_common(%{} = component, element, parent) do
    accessibility =
      %{}
      |> put_if(is_binary(element["accessible_label"]), "label", element["accessible_label"])
      |> put_if(
        is_binary(element["accessible_description"]),
        "description",
        element["accessible_description"]
      )

    component
    |> put_if(accessibility != %{}, "@accessibility", accessibility)
    |> put_if(parent == :row and is_number(element["weight"]), "weight", element["weight"])
    |> Map.put("id", id(element["key"]))
  end

  defp emit(acc, component), do: %{acc | components: [component | acc.components]}

  defp unmapped(acc, element, reason) do
    entry = %{
      "key" => field(element, "key"),
      "type" => field(element, "type"),
      "reason" => reason
    }

    %{acc | unmapped: [entry | acc.unmapped]}
  end

  defp field(%{} = element, name) when is_binary(:erlang.map_get(name, element)),
    do: element[name]

  defp field(_element, _name), do: nil

  # A2UI writes headings with Markdown heading markers, one to five.
  defp clamp_level(level) when is_integer(level), do: level |> max(1) |> min(5)
  defp clamp_level(_level), do: 1

  defp id(key), do: "e_" <> key

  defp put_if(map, true, key, value), do: Map.put(map, key, value)
  defp put_if(map, _false, _key, _value), do: map
end
