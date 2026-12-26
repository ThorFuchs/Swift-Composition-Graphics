# Charts and tables

How `Chart` and `Table` read their data in both dialects, and how they are drawn.

## Charts

A chart is read in either spelling. Both name the rows of data, the series to draw and the key
of the x value.

**ChatKit props:**

```text
<Chart
  height={200}
  data={[{ month: "Jan", revenue: 12, cost: 8 }, { month: "Feb", revenue: 15, cost: 9 }]}
  series={[
    { type: "bar", dataKey: "revenue", label: "Revenue", color: "blue" },
    { type: "line", dataKey: "cost", label: "Cost", color: "orange", curveType: "natural" }
  ]}
  xAxis={{ dataKey: "month", labels: { Jan: "January" } }}
  showYAxis
/>
```

**Export dialect, one `content` object:**

```text
<chart content={{
  chartType: "bar",
  data: [{ quarter: "Q1", sales: 40 }, { quarter: "Q2", sales: 52 }],
  series: [{ dataKey: "sales", label: "Sales", valueSuffix: " k" }],
  xKey: "quarter",
  meta: { title: "Sales", description: "By quarter", footer: "Synthetic data" },
  yAxisMin: 0
}}/>
```

Keys inside `content` take precedence over attributes of the same name.

| Key | Values |
| --- | --- |
| `data` | An array of objects, one per x value. Values that are not finite numbers are left out. |
| `series` | An array of `{ dataKey (or key), label (or name), type, color, stack (or stackId), valueSuffix, curveType }`. |
| `chartType`, `type` | The default series type: `bar` (default), `line` or `area`. Each series may set its own `type`. |
| `xKey`, `xAxis` | The x key: `xKey`, `xAxis.dataKey`, or `xAxis` as a string. |
| `xAxis` object | `hide` leaves out the x labels; `labels` renames x values on the axis; `label` is the axis title. |
| `xAxisLabel` | The x axis title. |
| `yAxisMin`, `yAxisMax`, `yAxis.domain` | The value range; otherwise it is widened to nice ticks around the data and zero. |
| `showYAxis`, `yAxis` (boolean) | Whether to draw y labels (default true). |
| `showLegend` | Whether to draw the legend (default: when there are several series). |
| `height` | The height of the plot, 80 … 600 pt (default 220). |
| `curveType` | For lines and areas: d3's `linear`, `natural`, `step`, `stepBefore`, `stepAfter`, `basis`, `basisOpen`, `bumpX`, `bumpY`, `monotone` (default). Closed variants are drawn open. |
| `barGap`, `barCategoryGap` | Space between the bars of one x, and on each side of a group: points or `"N%"` of the band. |
| `meta` | `title`, `description` above the plot, `footer` below. `title` may also be an attribute. |

Series colors take a chart palette name (`blue`, `purple`, `orange`, `green`, `red`, `yellow`,
`pink`) or any color; without one, series take the palette in order.

Bars with the same `stack` are stacked, positive values upwards and negative values downwards
from zero; other bars stand side by side. Lines and areas with the same `stack` are drawn on top
of each other in order. When every series shares one `valueSuffix`, the y labels carry it.

Y ticks are 1, 2 or 5 times a power of ten, as in d3. X labels that would collide are thinned to
every n-th label and noted as `truncated`. A chart that lacks data, series or an x key is drawn as
a placeholder and noted as `notYetSupported`.

## Tables

```text
<Table>
  <Table.Row header>
    <Table.Cell><Text value="Plan"/></Table.Cell>
    <Table.Cell align="end"><Text value="Seats"/></Table.Cell>
  </Table.Row>
  <Table.Row>
    <Table.Cell><Text value="Team"/></Table.Cell>
    <Table.Cell align="end"><Text value="12"/></Table.Cell>
  </Table.Row>
</Table>
```

Rows are `Table.Row` (`table-row`, `tr`), directly under the table or inside `thead`, `tbody`
and `tfoot`. Cells are any widgets inside a row: `Table.Cell` (`table-cell`, `td`, `th`) or bare
text. Any other child of the table becomes a row of one cell.

| Attribute | On | Effect |
| --- | --- | --- |
| `header` | row | Header row: its text is semibold and secondary unless set. Rows in `thead` and `th` cells are headers too. |
| `colSpan` | cell | The cell spans that many columns (at most 24). |
| `rowSpan` | cell | The cell spans that many rows, at most to the last one. The rows below leave out its columns. |
| `divider` | row | `false` leaves out the line above the row. |
| `align` | cell | Placement of the cell's content: `start`, `center`, `end`. |
| `vAlign` | cell or row | `top` (default), `center` or `middle`, `bottom` or `end`. |
| `gap`, `columnGap` | table | Space between columns (default 12 pt). |
| `colSize` | cell | Not drawn yet: noted as `notYetSupported`. |

All rows share column widths. Each column starts at the widest natural width of its cells; when
the columns fit, they grow in proportion to fill the width, and when they do not, each shrinks
towards its smallest width. Rows are separated by a rule, stronger below the header. A rule leaves out
the columns of a cell that goes on below it, and parts between headings that span several columns.
