# Describe each record breakdown once. The SQL read, chart, keyboard route
# and reset plan are generated together. These identifiers belong to the
# reviewed project schema. Never interpolate display text into a query.
@(
 [pscustomobject]@{field='Status';input='StateIn';report='ByState';control='chtStates';summary='Summary';caption='status'}
 [pscustomobject]@{field='Priority';input='PriorityIn';report='ByPriority';control='chtPriority';summary='Priority summary';caption='priority'}
)
