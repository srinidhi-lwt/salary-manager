import { Alert, Badge, Button, Group, Paper, SegmentedControl, SimpleGrid, Skeleton, Stack, Table, Text, Title } from '@mantine/core'
import { useQuery } from '@tanstack/react-query'
import { useState } from 'react'

import { ApiError } from '../../api/client'
import type { CyclePage as Page } from '../../api/cycles'
import { fetchCycle, NOT_RATED_SCORE } from '../../api/cycles'
import { formatDateTime } from '../../lib/format'
import { Link } from '../../lib/Link'
import { navigate } from '../../lib/router'
import { CountryWord, DepartmentWord } from '../rules/RuleWords'

const count = (n: number) => n.toLocaleString('en-IN')

// One appraisal cycle: how many employees it applies to, who is left out and
// why, and where the employees in it are, by country, rating and department.
export function CyclePage({ id }: { id: number }) {
  const cycle = useQuery({ queryKey: ['cycle', id], queryFn: () => fetchCycle(id) })

  return (
    <Stack gap="lg">
      <Link to="/cycles" size="sm">
        ← Appraisal cycles
      </Link>
      {cycle.isError ? (
        <Alert color={cycle.error instanceof ApiError && cycle.error.status === 404 ? 'gray' : 'red'} title="Couldn't load this cycle">
          {cycle.error instanceof ApiError && cycle.error.status === 404 ? 'There is no such appraisal cycle.' : 'Please try again in a moment.'}
        </Alert>
      ) : !cycle.data ? (
        <Skeleton height={420} radius="md" />
      ) : (
        <CycleDetails page={cycle.data} />
      )}
    </Stack>
  )
}

function CycleDetails({ page }: { page: Page }) {
  const { review_cycle: cycle, roster } = page
  const draft = cycle.status === 'draft'
  const leftOut = roster.left_out.on_notice + roster.left_out.too_new

  return (
    <>
      <Group justify="space-between" align="flex-end">
        <div>
          <Group gap="sm">
            <Title order={2}>{cycle.name} appraisal cycle</Title>
            <Badge variant={draft ? 'outline' : 'light'} color={draft ? 'orange' : 'green'} tt="none">
              {draft ? 'Draft' : 'Published'}
            </Badge>
          </Group>
        </div>
        <Group gap="sm">
          <Button variant={page.rules ? 'default' : 'filled'} onClick={() => navigate(`/appraisal-rules?cycle=${cycle.id}`)}>
            {page.rules ? 'See its appraisal rules' : 'Set appraisal rules'}
          </Button>
          {/* Publishing happens on the review page; after, it shows the pay changes. */}
          <Button color="grape" onClick={() => navigate(`/cycles/${cycle.id}/review`)} disabled={draft && !page.rules}>
            {draft ? 'Review' : 'Pay changes'}
          </Button>
        </Group>
      </Group>


      <SimpleGrid cols={{ base: 2, md: 4 }} spacing="md">
        <Stat label="In this cycle" value={count(roster.in_cycle)} note={`${count(roster.in_cycle - roster.not_rated)} rated${roster.not_rated > 0 ? ` · ${count(roster.not_rated)} not rated, counted as ${NOT_RATED_SCORE}` : ''}`} strong />
        <Stat label="Promoted" value={count(roster.promoted)} note="in the cycle, rated 8 or more" />
        <Stat label="Left out" value={count(leftOut)} note="on notice or joined recently" />
        <Stat label="Contractors" value={count(roster.contractors)} note="in this cycle · raise only" />
      </SimpleGrid>

      <Paper withBorder radius="md" p="lg">
        <Title order={3} fz={18} mb="sm">
          Rules
        </Title>
        {page.rules ? (
          <Text>
            Set by <b>{page.rules.applied_by}</b> · last applied {formatDateTime(page.rules.applied_at)}
          </Text>
        ) : (
          <Text c="dimmed">No appraisal rules set for {cycle.name} yet.</Text>
        )}
      </Paper>


      <InTheCycle page={page} />
    </>
  )
}

// Who is in the cycle, by country or by department (a switch), and rating.
function InTheCycle({ page }: { page: Page }) {
  const [by, setBy] = useState<'country' | 'department'>('country')
  const { roster } = page
  const rows =
    by === 'country'
      ? page.countries.map((c) => ({ id: c.id, name: <CountryWord>{c.name}</CountryWord>, row: roster.by_country.find((x) => x.country_id === c.id) }))
      : page.departments.map((d) => ({
          id: d.id,
          name: <DepartmentWord>{d.name}</DepartmentWord>,
          row: roster.by_department.find((x) => x.department_id === d.id),
        }))
  const scoreTotal = (score: number) => roster.by_country.reduce((sum, c) => sum + (c.by_score[score] ?? 0), 0)

  return (
    <Paper withBorder radius="md">
      <Group justify="space-between" px="lg" pt="md" pb="xs">
        <Title order={3} fz={18}>
          In the cycle
        </Title>
        <SegmentedControl
          aria-label="Show rows by"
          color="grape"
          value={by}
          onChange={(value) => setBy(value as 'country' | 'department')}
          data={[
            { value: 'country', label: 'By country' },
            { value: 'department', label: 'By department' },
          ]}
        />
      </Group>
      <Table.ScrollContainer minWidth={800}>
        <Table verticalSpacing="sm" horizontalSpacing="lg" withColumnBorders aria-label="In the cycle by rating">
          <Table.Thead>
            <Table.Tr>
              <Table.Th>{by === 'country' ? 'Country' : 'Department'}</Table.Th>
              {page.rating_levels.map((level) => (
                <Table.Th key={level.id} ta="right" title={level.label}>
                  Rated {level.score}
                </Table.Th>
              ))}
              <Table.Th ta="right">Employees</Table.Th>
            </Table.Tr>
          </Table.Thead>
          <Table.Tbody>
            {rows.map(({ id, name, row }) => (
              <Table.Tr key={id}>
                <Table.Td>{name}</Table.Td>
                {page.rating_levels.map((level) => (
                  <Table.Td key={level.id} ta="right">
                    {count(row?.by_score[level.score] ?? 0)}
                  </Table.Td>
                ))}
                <Table.Td ta="right" fw={700}>
                  {count(row?.people ?? 0)}
                </Table.Td>
              </Table.Tr>
            ))}
            <Table.Tr bg="gray.0">
              <Table.Td fw={700}>{by === 'country' ? 'All countries' : 'All departments'}</Table.Td>
              {page.rating_levels.map((level) => (
                <Table.Td key={level.id} ta="right" fw={700}>
                  {count(scoreTotal(level.score))}
                </Table.Td>
              ))}
              <Table.Td ta="right" fw={800}>
                {count(roster.in_cycle)}
              </Table.Td>
            </Table.Tr>
          </Table.Tbody>
        </Table>
      </Table.ScrollContainer>
    </Paper>
  )
}

function Stat({ label, value, note, strong = false }: { label: string; value: string; note: string; strong?: boolean }) {
  return (
    <Paper withBorder radius="md" p="md" bg={strong ? 'grape.0' : undefined} data-testid={`stat-${label}`}>
      <Text size="sm" c="dimmed">
        {label}
      </Text>
      <Text fz={30} fw={800} c={strong ? 'grape.8' : undefined}>
        {value}
      </Text>
      <Text size="xs" c="dimmed">
        {note}
      </Text>
    </Paper>
  )
}
