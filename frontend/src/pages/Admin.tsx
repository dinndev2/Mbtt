import { useEffect, useState, useContext } from 'react'
import { AuthContext } from '../api/AuthContext';
import { Button } from '../ui/Button';
import { Label, Muted } from '../ui';
import Places from '../Admin/Places/Places';

type IntegrityRecord = { id: number; label: string }
type IntegrityFinding = {
  check: string
  severity: 'error' | 'warning'
  records: IntegrityRecord[]
  description: string
}
type DeferredCheck = { check: string; reason: string }

export default function Admin() {
  const auth = useContext(AuthContext)
  const user = auth?.user
  const API = `${import.meta.env.VITE_API_URL}/data_integrity_checks`
  const [findings, setFindings] = useState<IntegrityFinding[]>([])
  const [deferredChecks, setDeferredChecks] = useState<DeferredCheck[]>([])
  const [integrityLoading, setIntegrityLoading] = useState(true)
  const [integrityError, setIntegrityError] = useState('')

  useEffect(() => {
    const controller = new AbortController()

    fetch(API, { credentials: 'include', signal: controller.signal })
      .then(async (response) => {
        if (!response.ok) throw new Error(`Could not load integrity findings (${response.status}).`)
        return response.json()
      })
      .then((data: { findings: IntegrityFinding[]; deferred_checks: DeferredCheck[] }) => {
        setFindings(data.findings)
        setDeferredChecks(data.deferred_checks)
        setIntegrityLoading(false)
      })
      .catch((error: unknown) => {
        if (!controller.signal.aborted) {
          setIntegrityError(error instanceof Error ? error.message : 'Could not load integrity findings.')
          setIntegrityLoading(false)
        }
      })

    return () => controller.abort()
  }, [API])

  return <>
    <header className="border-b border-divider">
      <div className="mx-auto flex w-full max-w-7xl items-center justify-between gap-4 px-4 py-3 sm:px-10">
        <div className="min-w-0">
          <Label>MBTT Admin</Label>
          <Muted as="p" className="truncate text-sm">{user?.email}</Muted>
        </div>
        <Button variant="secondary" className="shrink-0" onClick={ ( ) => auth?.logout() }>Log out</Button>
      </div>
    </header>
    <section className="mx-auto w-full max-w-7xl px-4 py-6 sm:px-10" aria-labelledby="integrity-heading" aria-busy={integrityLoading}>
      <h2 id="integrity-heading" className="text-xl font-semibold">Data integrity worklist</h2>
      {integrityLoading && <p role="status" className="mt-3">Loading data integrity findings…</p>}
      {!integrityLoading && integrityError && <p role="alert" className="mt-3 text-red-700">{integrityError} Refresh the page to try again.</p>}
      {!integrityLoading && !integrityError && <>
        {findings.length === 0 && <p role="status" className="mt-3">No findings were reported by completed checks.</p>}
        {(['error', 'warning'] as const).map((severity) => {
          const groupedFindings = findings.filter((finding) => finding.severity === severity)
          return <section key={severity} className="mt-5" aria-labelledby={`integrity-${severity}`}>
            <h3 id={`integrity-${severity}`} className="text-lg font-medium capitalize">{severity}s</h3>
            {groupedFindings.length === 0 ? <p className="mt-2">No {severity}s.</p> :
              <ul className="mt-2 space-y-3">
                {groupedFindings.map((finding) => <li key={`${finding.check}-${finding.records.map((record) => record.id).join('-')}`} className="rounded border border-divider p-3">
                  <h4 className="font-medium">{finding.check}</h4>
                  <p className="mt-2"><strong>Recommended action:</strong> {finding.description}</p>
                  <h5 className="mt-2 font-medium">Affected records</h5>
                  {finding.records.length === 0 ? <p className="mt-1">No affected records were listed.</p> :
                    <ul className="mt-1 list-inside list-disc">
                      {finding.records.map((record) => <li key={record.id}>{record.label} (record #{record.id})</li>)}
                    </ul>}
                </li>)}
              </ul>}
          </section>
        })}
        <section className="mt-6" aria-labelledby="integrity-deferred">
          <h3 id="integrity-deferred" className="text-lg font-medium">Deferred checks (not run)</h3>
          {deferredChecks.length === 0 ? <p className="mt-2">No checks are currently deferred.</p> :
            <ul className="mt-2 list-inside list-disc space-y-2">
              {deferredChecks.map((check) => <li key={check.check}><strong>{check.check}:</strong> {check.reason}</li>)}
            </ul>}
        </section>
      </>}
    </section>
    <Places />
   </>
}

