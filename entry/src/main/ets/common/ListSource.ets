/** LazyForEach 数据源。替换快照时仅为当前可见行重建节点。 */
export class ListSource<T> implements IDataSource {
  private rows: T[] = [];
  private listeners: DataChangeListener[] = [];
  version: number = 0;

  totalCount(): number { return this.rows.length; }
  getData(index: number): T { return this.rows[index]; }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (!this.listeners.includes(listener)) this.listeners.push(listener);
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    this.listeners = this.listeners.filter(item => item !== listener);
  }

  replace(rows: T[]): void {
    this.rows = rows;
    this.version++;
    this.listeners.forEach(listener => listener.onDataReloaded());
  }
}
