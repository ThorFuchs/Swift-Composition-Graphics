# Visual answers

Explain something with a picture: options, steps, decisions and numbers with their chart.

## Overview

Each example is one source in the language `widget` or `composition`. `Examples/Catalog/Answers` in the
repository holds the editable files, drawings at 320 and 640 points in light and dark, and three more
answers: strengths and limitations, a numeric comparison, and before and after.

The engine places what you write. For a graph whose nodes and edges have to be arranged automatically,
use Mermaid or Graphviz.

### Two options with their trade-offs

![Two cards side by side: files on the device, with two gains and one cost, and files in a shared folder, with two gains and one cost](two-options-640)

Put each option in a grid cell, so that both have the same width. Mark gains and costs with an icon as
well as a color, and end with the case in which to choose the option.

### A process in three steps

![Three numbered cards connected by arrows: collect, decide, schedule](three-steps-640)

```text
<Card size="full" gap={3}>
  <Title value="Plan the week in three steps" size="sm" />
  <Row gap={2} align="stretch">
    <Box flex={1} width={150} padding={3} gap={2} radius="lg" background="surface" border={{ size: 1, color: "default" }}>
      <Row gap={2}><Badge label="1" color="info" variant="solid" /><Spacer /><Icon name="inbox" size="lg" color="info" /></Row>
      <Text value="Collect" weight="semibold" />
      <Text value="Write every task on one list." size="sm" color="secondary" />
    </Box>
    <Col justify="center"><Icon name="arrow-right" size="xl" color="secondary" /></Col>
    <Box flex={1} width={150} padding={3} gap={2} radius="lg" background="surface" border={{ size: 1, color: "default" }}>
      <Row gap={2}><Badge label="2" color="info" variant="solid" /><Spacer /><Icon name="list-checks" size="lg" color="info" /></Row>
      <Text value="Decide" weight="semibold" />
      <Text value="Keep what matters this week, drop the rest." size="sm" color="secondary" />
    </Box>
    <Col justify="center"><Icon name="arrow-right" size="xl" color="secondary" /></Col>
    <Box flex={1} width={150} padding={3} gap={2} radius="lg" background="surface" border={{ size: 1, color: "default" }}>
      <Row gap={2}><Badge label="3" color="info" variant="solid" /><Spacer /><Icon name="calendar" size="lg" color="info" /></Row>
      <Text value="Schedule" weight="semibold" />
      <Text value="Give each task a day and a fixed slot." size="sm" color="secondary" />
    </Box>
  </Row>
</Card>
```

Rows do not reflow. For a narrow column, stack the cards and turn the arrows, as
`three-steps.narrow.widget` does.

### A question with two branches

![A question with two branches: yes leads to sharing a link, no leads to sending a PDF](decision-640)

### A figure, a chart and the conclusion

![78 percent completed forms, a bar chart from January to June and the conclusion that the shorter form helped](combined-answer-640)

The repository holds this answer in the ChatKit spelling and in the export spelling. Both give the same
drawing.

### A checked profile

A `composition` request names a profile and holds only data. This one draws two numbers and their
difference:

```json
{
  "schemaVersion": 1,
  "profile": "composition.comparison-card",
  "input": {
    "left": {
      "title": "Paper form",
      "value": 14,
      "unit": "min"
    },
    "right": {
      "title": "Online form",
      "value": 5,
      "unit": "min"
    }
  },
  "parameters": {
    "showDifference": true
  },
  "style": {
    "variant": "outlined"
  },
  "frame": {
    "width": 640,
    "height": 200,
    "unit": "pt",
    "padding": 20
  }
}
```

